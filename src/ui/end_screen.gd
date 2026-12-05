class_name EndScreen
extends Control
## Endsequenz und Endstatistik (Plan 2.5: „Der letzte Baum fällt live, Stille, eine leere
## Ebene, danach Statistik. Keine Moralpredigt.“).
##
## Ablauf nach dem letzten Baum ([method start_sequence]):
## 1. Ausblenden: HUD, Ereignisse, Shop und Ticker verschwinden in [constant FADE_S] Sekunden.
##    Die Ego-Sicht bleibt (Orbitalstation über der leeren Ebene).
## 2. Stille: nur eine kleine Zeile „Restbestand: 0 Bäume“, bis [constant REPORT_AT_S].
## 3. Abschlussbericht: Kennzahlen aus [EndReport] und die Erfolge mit ihren Zeiten.
## Ein Klick oder eine Taste überspringt die Stille. „Ebene betrachten“ blendet den Bericht
## aus (Umsehen bleibt möglich, ein kleiner Button holt ihn zurück), „Neue Partie“ fragt
## einmal nach und meldet dann [signal new_game_requested].

## Bericht gezeigt bzw. ausgeblendet („Ebene betrachten“): Welt darf Umsehen annehmen.
signal viewing_changed(viewing: bool)
## Der Spieler will nach dem Ende neu beginnen (nach Rückfrage).
signal new_game_requested
## „Weiterwirtschaften“ (Endlos, FORTSCHRITT 7.6) gewählt.
signal continue_requested

enum Phase { IDLE, FADING, SILENCE, REPORT, VIEWING }

const FADE_S: float = 2.0
const REPORT_AT_S: float = 7.5
const CAPTION_FADE_S: float = 1.5
const REPORT_FADE_S: float = 0.6
const PANEL_WIDTH: float = 1060.0
const ICON_REPORT: Texture2D = preload("res://assets/icons/end_report.svg")

## Diese UI-Teile werden in der Endsequenz ausgeblendet (setzt die Hauptszene).
var faded: Array[CanvasItem] = []

var _phase: Phase = Phase.IDLE
var _t: float = 0.0
var _dim: ColorRect
var _caption: Label
var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _grid: GridContainer
var _ach_title: Label
var _ach_list: VBoxContainer
var _ach_scroll: ScrollContainer
var _ach_fade: TextureRect
var _footer: Label
var _view_button: Button
var _new_button: Button
var _continue_button: Button
var _reopen: Button
var _confirm: bool = false
var _report: EndReport = null


func _init() -> void:
	name = "EndScreen"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(0.02, 0.03, 0.02, 0.45)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	_caption = ToonTheme.world_label(24)
	_caption.name = "Caption"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.visible = false
	add_child(_caption)
	_build_panel()
	_reopen = ToonTheme.buy_button(220.0)
	_reopen.name = "ReopenButton"
	_reopen.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_reopen.visible = false
	_reopen.pressed.connect(show_report)
	add_child(_reopen)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.offset_top = -120.0
	_caption.offset_bottom = -80.0
	_caption.offset_left = -400.0
	_caption.offset_right = 400.0
	_reopen.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_reopen.offset_left = -244.0
	_reopen.offset_top = -58.0
	_reopen.offset_right = -24.0
	_reopen.offset_bottom = -24.0
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill()


func _unhandled_input(event: InputEvent) -> void:
	if _phase != Phase.FADING and _phase != Phase.SILENCE:
		return
	var press: bool = (
		(event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
		or (event is InputEventKey and (event as InputEventKey).pressed)
	)
	if press:
		show_report()
		get_viewport().set_input_as_handled()


## Startet die Endsequenz (Ausblenden, Stille, Bericht).
func start_sequence() -> void:
	_phase = Phase.FADING
	_t = 0.0
	visible = true
	_caption.text = tr("END_SILENCE")
	_caption.visible = true
	_caption.modulate.a = 0.0
	_panel.visible = false
	_dim.visible = false
	_reopen.visible = false
	set_process(true)


## Springt direkt zur Stille (Screenshots): UI ausgeblendet, nur die Zeile sichtbar.
func show_silence() -> void:
	start_sequence()
	_set_faded_alpha(0.0)
	_phase = Phase.SILENCE
	_t = FADE_S + CAPTION_FADE_S
	_caption.modulate.a = 1.0


## Zeigt den Abschlussbericht (auch direkt, z. B. nach dem Laden eines beendeten Spiels).
func show_report() -> void:
	_set_faded_alpha(0.0)
	_report = GameManager.session.end_report() if GameManager.is_running() else null
	_fill()
	visible = true
	_caption.visible = false
	_panel.visible = true
	_dim.visible = true
	_reopen.visible = false
	_confirm = false
	if _phase != Phase.REPORT and _phase != Phase.VIEWING:
		_panel.modulate.a = 0.0
	_phase = Phase.REPORT
	_t = 0.0
	set_process(true)
	viewing_changed.emit(false)


## „Ebene betrachten“: Bericht ausblenden, Umsehen erlauben, Button zum Zurückholen.
func view_plain() -> void:
	_phase = Phase.VIEWING
	_panel.visible = false
	_dim.visible = false
	_reopen.visible = true
	_reopen.text = tr("END_REOPEN")
	viewing_changed.emit(true)


## Alles zurücksetzen (neue Partie): UI wieder einblenden.
func reset() -> void:
	_phase = Phase.IDLE
	set_process(false)
	visible = false
	_caption.visible = false
	_panel.visible = false
	_dim.visible = false
	_reopen.visible = false
	_confirm = false
	_set_faded_alpha(1.0)


func phase() -> Phase:
	return _phase


func is_report_shown() -> bool:
	return visible and _panel.visible


func is_silence_shown() -> bool:
	return visible and _caption.visible and not _panel.visible


## Gezeigte Endstatistik oder null.
func shown_report() -> EndReport:
	return _report


## Buttons (Tests).
func view_button() -> Button:
	return _view_button


func continue_button() -> Button:
	return _continue_button


func new_game_button() -> Button:
	return _new_button


func reopen_button() -> Button:
	return _reopen


## Alle Texte des Berichts, mit „ | “ verbunden (Tests).
func text() -> String:
	var parts: PackedStringArray = [_title.text, _subtitle.text]
	for c: Node in _grid.get_children():
		if c is Label and not c.is_queued_for_deletion():
			parts.append((c as Label).text)
	parts.append(_ach_title.text)
	for row: Node in _ach_list.get_children():
		if row.is_queued_for_deletion():
			continue
		for l: Node in row.get_children():
			if l is Label:
				parts.append((l as Label).text)
	parts.append(_footer.text)
	return " | ".join(parts)


## Stand halten (Screenshots): keine Überblendung mehr.
func set_frozen(on: bool) -> void:
	set_process(not on)
	if on:
		_panel.modulate.a = 1.0
		_caption.modulate.a = 1.0


func _process(delta: float) -> void:
	_t += delta
	match _phase:
		Phase.FADING:
			_set_faded_alpha(1.0 - clampf(_t / FADE_S, 0.0, 1.0))
			if _t >= FADE_S:
				_phase = Phase.SILENCE
		Phase.SILENCE:
			_caption.modulate.a = clampf((_t - FADE_S) / CAPTION_FADE_S, 0.0, 1.0)
			if _t >= REPORT_AT_S:
				show_report()
		Phase.REPORT:
			_panel.modulate.a = clampf(_t / REPORT_FADE_S, 0.0, 1.0)
			if _t >= REPORT_FADE_S:
				set_process(false)
		_:
			set_process(false)


## Verlauf über dem unteren Rand der Erfolgsliste (Papierfarbe nach unten deckend).
func _fade_strip() -> TextureRect:
	var g: Gradient = Gradient.new()
	g.set_color(0, Color(ToonTheme.COLOR_PAPER, 0.0))
	g.set_color(1, ToonTheme.COLOR_PAPER)
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 4
	tex.height = 64
	var r: TextureRect = TextureRect.new()
	r.name = "ListFade"
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.anchor_left = 0.0
	r.anchor_right = 1.0
	r.anchor_top = 1.0
	r.anchor_bottom = 1.0
	r.offset_top = -44.0
	r.offset_right = -14.0
	return r


## Verlauf nur, solange unter der Liste noch Einträge folgen.
func _update_fade() -> void:
	var bar: VScrollBar = _ach_scroll.get_v_scroll_bar()
	_ach_fade.visible = (
		bar.max_value - bar.page > 1.0 and bar.value < bar.max_value - bar.page - 1.0
	)


## true, solange der Verlauf am Listenende steht (Tests).
func list_fade_shown() -> bool:
	return _ach_fade.visible


func _set_faded_alpha(a: float) -> void:
	for item: CanvasItem in faded:
		if is_instance_valid(item):
			item.modulate.a = a


func _on_new_game() -> void:
	if not _confirm:
		_confirm = true
		_new_button.text = tr("END_NEW_GAME_CONFIRM")
		return
	_confirm = false
	new_game_requested.emit()


func _fill() -> void:
	_title.text = tr("END_TITLE")
	_subtitle.text = tr("END_SUBTITLE")
	_footer.text = tr("END_FOOTER")
	_view_button.text = tr("END_VIEW")
	_continue_button.text = tr("END_CONTINUE")
	_continue_button.tooltip_text = tr("END_CONTINUE_HINT")
	_new_button.text = tr("END_NEW_GAME_CONFIRM") if _confirm else tr("END_NEW_GAME")
	_caption.text = tr("END_SILENCE")
	_reopen.text = tr("END_REOPEN")
	var r: EndReport = _report
	_clear(_grid)
	_clear(_ach_list)
	if r == null:
		return
	var fmt: NumberFormat = GameManager.number_format
	_row(tr("END_ROW_TIME"), fmt.duration(r.play_time_s), ToonTheme.COLOR_TEXT)
	_row(tr("END_ROW_TREES"), fmt.number(r.felled), ToonTheme.COLOR_TEXT)
	_row(tr("END_ROW_AREA"), tr("END_AREA_VALUE") % fmt.number(r.area_km2), ToonTheme.COLOR_TEXT)
	_row(
		tr("END_ROW_SPECIES"),
		tr("END_SPECIES_VALUE") % [fmt.integer(r.species_lost), fmt.integer(r.species_total)],
		ToonTheme.COLOR_TEXT
	)
	_row(tr("END_ROW_CO2"), tr("END_CO2_VALUE") % fmt.number(r.co2_t), ToonTheme.COLOR_TEXT)
	_row(tr("END_ROW_REVENUE"), fmt.money(r.total_earned), ToonTheme.COLOR_ACCENT)
	_row(tr("END_ROW_CLICKS"), fmt.integer(r.clicks), ToonTheme.COLOR_TEXT)
	_row(tr("END_ROW_BRIBES"), fmt.integer(r.inspector_bribes), ToonTheme.COLOR_TEXT)
	_row(
		tr("END_ROW_RESISTANCE"),
		(
			tr("END_RESISTANCE_VALUE")
			% [fmt.integer(r.resistances_paid), fmt.integer(r.resistances_faced)]
		),
		ToonTheme.COLOR_TEXT
	)
	for c: Dictionary in r.concessions:
		_row(
			tr("END_ROW_CONCESSION") % fmt.integer(c["run"] as int),
			(
				tr("END_CONCESSION_VALUE")
				% [fmt.number(c["trees"] as float), fmt.duration(c["time_s"] as float)]
			),
			ToonTheme.COLOR_TEXT
		)
	if r.finale_s >= 0.0:
		_row(
			tr("END_ROW_FINALE"),
			tr("END_FINALE_VALUE") % [fmt.duration(r.finale_s), fmt.integer(r.pull_snaps)],
			ToonTheme.COLOR_TEXT
		)
	_ach_title.text = (
		tr("END_ACHIEVEMENTS")
		% [fmt.integer(r.achievements_unlocked()), fmt.integer(r.achievements_total)]
	)
	for e: EndReport.AchievementEntry in r.achievements:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var name_label: Label = ToonTheme.label(13, ToonTheme.COLOR_TEXT)
		name_label.text = tr(e.title_key)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.clip_text = true
		row.add_child(name_label)
		var time_label: Label = ToonTheme.label(13, ToonTheme.COLOR_MUTED)
		# Still nachgetragene Erfolge (älterer Spielstand) haben keine bekannte Zeit.
		time_label.text = fmt.duration(e.time_s) if e.has_time() else "–"
		time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(time_label)
		# Platz für die Bildlaufleiste.
		var gap: Control = Control.new()
		gap.custom_minimum_size = Vector2(14, 0)
		row.add_child(gap)
		_ach_list.add_child(row)


func _build_panel() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.visible = false
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 22)
	style.border_width_top = 6
	style.border_color = ToonTheme.COLOR_INK
	style.content_margin_left = 28.0
	style.content_margin_right = 28.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	center.add_child(_panel)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	var icon: TextureRect = TextureRect.new()
	icon.texture = ICON_REPORT
	icon.custom_minimum_size = Vector2(48, 48)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = ToonTheme.label(26, ToonTheme.COLOR_INK)
	titles.add_child(_title)
	_subtitle = ToonTheme.label(16, ToonTheme.COLOR_MUTED, true)
	titles.add_child(_subtitle)
	head.add_child(titles)
	v.add_child(head)
	v.add_child(_rule())
	var cols: HBoxContainer = HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	v.add_child(cols)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 7)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_stretch_ratio = 1.15
	cols.add_child(_grid)
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_ach_title = ToonTheme.label(15, ToonTheme.COLOR_ACCENT)
	right.add_child(_ach_title)
	# Paket Q (N7): Die Liste endete hart an der Kante; ein Verlauf zeigt jetzt, dass es weiter
	# geht, und verschwindet am Ende der Liste.
	var box: Control = Control.new()
	box.custom_minimum_size = Vector2(0, 330)
	right.add_child(box)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(scroll)
	_ach_scroll = scroll
	_ach_list = VBoxContainer.new()
	_ach_list.add_theme_constant_override("separation", 2)
	_ach_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_ach_list)
	_ach_fade = _fade_strip()
	box.add_child(_ach_fade)
	scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _update_fade())
	scroll.get_v_scroll_bar().changed.connect(_update_fade)
	v.add_child(_rule())
	_footer = ToonTheme.label(13, ToonTheme.COLOR_LOCKED, true)
	v.add_child(_footer)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_continue_button = ToonTheme.buy_button(240.0)
	_continue_button.name = "ContinueButton"
	_continue_button.pressed.connect(continue_requested.emit)
	buttons.add_child(_continue_button)
	_view_button = ToonTheme.buy_button(240.0)
	_view_button.name = "ViewButton"
	_view_button.pressed.connect(view_plain)
	buttons.add_child(_view_button)
	_new_button = ToonTheme.buy_button(240.0)
	_new_button.name = "NewGameButton"
	_new_button.pressed.connect(_on_new_game)
	buttons.add_child(_new_button)
	v.add_child(buttons)


func _row(caption: String, value: String, color: Color) -> void:
	var a: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED)
	a.text = caption
	_grid.add_child(a)
	var b: Label = ToonTheme.label(17, color)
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

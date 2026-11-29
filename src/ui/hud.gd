class_name Hud
extends Control
## HUD (Plan 2.4, M2 Schritt 1): Kapital, Bäume/s, $/Baum, primär die Log-Leiste mit dem
## nächsten Wahrzeichen und der Prozent-Gag. Liest den Zustand nur über den GameManager;
## alle Zahlen kommen aus dem Core ([GameSession], [ProgressTrack], [NumberFormat]).

## Dauer (s), die ein kurzer Hinweis (z. B. „Kein Bestand in Reichweite.“) stehen bleibt.
const FLASH_SECONDS: float = 1.6

var _bar_ready: bool = false
var _controls_key: String = ""
## Kontext-Hinweis (z. B. „E: Einsteigen – Pick-up“), überdeckt den Steuerungs-Hinweis.
var _context_text: String = ""
var _flash_left: float = 0.0
## Höhe und Tempo im Fahrzeug (M5.5 Teil 3), unten über der Hinweiszeile.
var _readout: Label = null
## Letzte Maßstabswerte (für die Neuübersetzung bei Sprachwechsel).
var _scale_shown: bool = false
var _scale_mpp: float = 0.0
var _scale_tile: float = 0.0
## Anzahl Erfolge, für die der Tooltip zuletzt gebaut wurde (-1 = neu bauen).
var _tooltip_achievements: int = -1

@onready var _capital_value: Label = %CapitalValue
@onready var _rate_value: Label = %RateValue
@onready var _price_value: Label = %PriceValue
@onready var _click_label: Label = %ClickLabel
@onready var _product_label: Label = %ProductLabel
@onready var _percent_label: Label = %PercentLabel
@onready var _felled_label: Label = %FelledLabel
@onready var _log_bar: LogBar = %LogBar
@onready var _landmark_label: Label = %LandmarkLabel
@onready var _landmark_rest: Label = %LandmarkRest
@onready var _landmark_bar: ProgressBar = %LandmarkBar
@onready var _landmark_count: Label = %LandmarkCount
@onready var _species_label: Label = %SpeciesLabel
@onready var _hint_label: Label = %HintLabel
@onready var _crosshair: Crosshair = %Crosshair
@onready var _scale_bar: ScaleBar = %ScaleBar


func _ready() -> void:
	_readout = Label.new()
	_readout.name = "VehicleReadout"
	_readout.visible = false
	_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_readout.add_theme_font_override("font", MenuStyle.font(700))
	_readout.add_theme_font_size_override("font_size", 22)
	_readout.add_theme_color_override("font_color", MenuStyle.COLOR_PAPER)
	_readout.add_theme_color_override("font_outline_color", MenuStyle.COLOR_INK)
	_readout.add_theme_constant_override("outline_size", 8)
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readout.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_readout.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_readout.offset_top = -104.0
	_readout.offset_bottom = -72.0
	add_child(_readout)
	GameManager.session_started.connect(_on_session_started)
	GameManager.ticked.connect(refresh)
	GameManager.clicked.connect(_on_clicked)
	GameManager.purchased.connect(refresh)
	if GameManager.is_running():
		_on_session_started(GameManager.session.offline)
	else:
		refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		# Das Zahlenformat folgt der Sprache; der GameManager bekommt dieselbe Meldung.
		GameManager.number_format.set_locale(TranslationServer.get_locale())
		_bar_ready = false
		_tooltip_achievements = -1
		refresh()
		show_scale(_scale_shown, _scale_mpp, _scale_tile)


## Übersetzungs-Key des Steuerungs-Hinweises (im Spiel bzw. bei offener Beschaffung).
func set_controls_hint(key: String) -> void:
	if key == _controls_key:
		return
	_controls_key = key
	if _flash_left <= 0.0:
		_hint_label.text = _base_hint()


## Kontext-Hinweis (fertiger Text, "" = keiner), z. B. am Fahrzeug „E: Einsteigen“.
func set_context_hint(text: String) -> void:
	if text == _context_text:
		return
	_context_text = text
	if _flash_left <= 0.0:
		_hint_label.text = _base_hint()


## Höhe über Grund und Tempo im Fahrzeug ("" blendet aus).
func set_vehicle_readout(text: String) -> void:
	_readout.text = text
	_readout.visible = text != ""


func vehicle_readout() -> String:
	return _readout.text if _readout.visible else ""


func _base_hint() -> String:
	return _context_text if _context_text != "" else _controls_key


## Zeigt [param key] kurz statt des Steuerungs-Hinweises (z. B. Schlag ins Leere).
func flash_hint(key: String) -> void:
	_flash_left = FLASH_SECONDS
	_hint_label.text = key


## Aktueller Text-Key der Hinweiszeile (für Tests).
func hint_key() -> String:
	return _hint_label.text


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left -= delta
	if _flash_left <= 0.0:
		_hint_label.text = _base_hint()


## Maßstabsangabe aus der Höhe (Plan 3.4): [param m_per_px] Meter je Bildpunkt in der
## Bildmitte, [param tile_m] Kachelgröße (0 = je Bildpunkt). [param shown] = false blendet
## sie aus (in Bodennähe, unter 250 m Augenhöhe).
func show_scale(shown: bool, m_per_px: float = 0.0, tile_m: float = 0.0) -> void:
	# Letzte Werte merken, damit ein Sprachwechsel die Zeile neu übersetzt.
	_scale_shown = shown
	_scale_mpp = m_per_px
	_scale_tile = tile_m
	if not shown or m_per_px <= 0.0:
		_scale_bar.visible = false
		return
	_scale_bar.visible = true
	_scale_bar.update_scale(m_per_px, tile_m, GameManager.number_format)


## true, solange die Maßstabsangabe sichtbar ist.
func is_scale_shown() -> bool:
	return _scale_bar.visible


## Zielhilfe hervorheben, wenn ein Baum in Reichweite im Fadenkreuz liegt.
func set_target_active(active: bool) -> void:
	_crosshair.target_active = active


## Treffer: Fadenkreuz pulsiert kurz.
func pulse_crosshair() -> void:
	_crosshair.pulse()


## Alle Anzeigen aus dem aktuellen Zustand neu setzen.
func refresh() -> void:
	if not GameManager.is_running():
		return
	var session: GameSession = GameManager.session
	var fmt: NumberFormat = GameManager.number_format
	if not _bar_ready:
		_log_bar.setup(session.defs.target_trees, session.defs.landmarks, fmt)
		_bar_ready = true
	var st: GameSession.Stats = session.stats()
	_capital_value.text = fmt.money(st.capital)
	_rate_value.text = tr("HUD_PER_SECOND") % fmt.number(st.trees_per_second)
	_price_value.text = fmt.money(st.price_per_tree)
	_click_label.text = tr("HUD_CLICK_POWER") % fmt.number(st.click_trees)
	_product_label.text = tr("HUD_PRODUCT") % tr(st.product_name_key)
	_product_label.tooltip_text = _product_label.text
	_percent_label.text = tr("HUD_FOREST_LEFT") % fmt.percent_remaining(st.felled, st.target)
	_felled_label.text = tr("HUD_FELLED") % [fmt.number(st.felled), fmt.compact(st.target)]
	var v: ProgressTrack.View = ProgressTrack.compute(st.felled, st.target, session.defs.landmarks)
	_log_bar.fraction = v.log_fraction
	_landmark_count.text = (
		tr("HUD_LANDMARKS_REACHED") % [str(v.reached_count), str(v.landmark_count)]
	)
	_species_label.text = (
		tr("HUD_SPECIES") % [fmt.integer(st.species_lost), fmt.integer(st.species_total)]
	)
	_species_label.tooltip_text = tr("HUD_SPECIES_TOOLTIP")
	if st.achievements != _tooltip_achievements:
		_tooltip_achievements = st.achievements
		_landmark_count.tooltip_text = achievements_text()
	if v.next_index < 0:
		_landmark_label.text = tr("HUD_ALL_LANDMARKS")
		_landmark_rest.text = ""
		_landmark_bar.value = 1.0
	else:
		_landmark_label.text = tr("HUD_NEXT_LANDMARK") % tr(v.next_name_key)
		_landmark_rest.text = tr("HUD_TREES_TO_NEXT") % fmt.number(ceilf(v.trees_to_next))
		_landmark_bar.value = v.landmark_fraction


## Liste der freigeschalteten Erfolge (Tooltip der Wahrzeichen-Anzeige).
func achievements_text() -> String:
	if not GameManager.is_running():
		return ""
	var session: GameSession = GameManager.session
	var got: Array[Defs.LandmarkDef] = Achievements.unlocked(session.defs, session.state)
	var lines: PackedStringArray = [
		tr("ACH_LIST_TITLE") % [str(got.size()), str(session.defs.landmarks.size())]
	]
	if got.is_empty():
		lines.append(tr("ACH_LIST_EMPTY"))
	for lm: Defs.LandmarkDef in got:
		lines.append(tr("ACH_LIST_ROW") % [tr(lm.achievement_key), tr(lm.name_key)])
	return "\n".join(lines)


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_bar_ready = false
	_tooltip_achievements = -1
	refresh()


func _on_clicked(_trees: float) -> void:
	refresh()

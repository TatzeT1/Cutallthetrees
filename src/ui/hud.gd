class_name Hud
extends Control
## HUD (Plan 2.4, M2 Schritt 1): Kapital, Bäume/s, $/Baum, primär die Log-Leiste mit dem
## nächsten Wahrzeichen und der Prozent-Gag. Liest den Zustand nur über den GameManager;
## alle Zahlen kommen aus dem Core ([GameSession], [ProgressTrack], [NumberFormat]).

var _bar_ready: bool = false

@onready var _capital_value: Label = %CapitalValue
@onready var _rate_value: Label = %RateValue
@onready var _price_value: Label = %PriceValue
@onready var _click_label: Label = %ClickLabel
@onready var _percent_label: Label = %PercentLabel
@onready var _felled_label: Label = %FelledLabel
@onready var _log_bar: LogBar = %LogBar
@onready var _landmark_label: Label = %LandmarkLabel
@onready var _landmark_rest: Label = %LandmarkRest
@onready var _landmark_bar: ProgressBar = %LandmarkBar
@onready var _landmark_count: Label = %LandmarkCount
@onready var _hint_label: Label = %HintLabel
@onready var _crosshair: Crosshair = %Crosshair


func _ready() -> void:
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
		refresh()


## Übersetzungs-Key des Steuerungs-Hinweises (je Aufstiegsstufe verschieden, ab Teil C).
func set_controls_hint(key: String) -> void:
	_hint_label.text = key


## Zielhilfe hervorheben, wenn ein Baum unter dem Cursor liegt.
func set_target_active(active: bool) -> void:
	_crosshair.target_active = active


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
	_percent_label.text = tr("HUD_FOREST_LEFT") % fmt.percent_remaining(st.felled, st.target)
	_felled_label.text = tr("HUD_FELLED") % [fmt.number(st.felled), fmt.compact(st.target)]
	var v: ProgressTrack.View = ProgressTrack.compute(st.felled, st.target, session.defs.landmarks)
	_log_bar.fraction = v.log_fraction
	_landmark_count.text = (
		tr("HUD_LANDMARKS_REACHED") % [str(v.reached_count), str(v.landmark_count)]
	)
	if v.next_index < 0:
		_landmark_label.text = tr("HUD_ALL_LANDMARKS")
		_landmark_rest.text = ""
		_landmark_bar.value = 1.0
	else:
		_landmark_label.text = tr("HUD_NEXT_LANDMARK") % tr(v.next_name_key)
		_landmark_rest.text = tr("HUD_TREES_TO_NEXT") % fmt.number(ceilf(v.trees_to_next))
		_landmark_bar.value = v.landmark_fraction


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_bar_ready = false
	refresh()


func _on_clicked(_trees: float) -> void:
	refresh()

extends Node
## Hauptszene: startet die Partie (Spielstand laden, Offline nachrechnen) und verbindet
## Welt und UI (HUD, Ereignisse, schwebende Zahlen, Dialog „Während du weg warst“,
## Nanobot-Finale, Endsequenz mit Abschlussbericht).
## Die Spiellogik liegt im GameManager bzw. in src/core/.
##
## Startargument `-- --benchmark`: Ego-Benchmark auf einem neuen Spiel ohne Speichern
## (siehe [EgoBenchmark]); der Spielstand des Spielers wird dabei nie geladen oder geschrieben.

const ICON_CAPITAL: Texture2D = preload("res://assets/icons/capital.svg")
const ICON_TREE: Texture2D = preload("res://assets/icons/tree.svg")
const ICON_INSPECTOR: Texture2D = preload("res://assets/icons/inspector.svg")
const COLOR_MONEY: Color = Color(1.0, 0.86, 0.45)
const COLOR_EVENT: Color = Color(0.62, 0.9, 0.55)

var benchmark: EgoBenchmark = null
## Quartalsbericht, der wartet, bis der Offline-Dialog geschlossen ist.
var _pending_report: QuarterlyReport = null

@onready var world: GameWorld = $World
@onready var hud: Hud = $UI/Hud
@onready var floating: FloatingNumbers = $UI/FloatingNumbers
@onready var offline_dialog: OfflineDialog = $UI/OfflineDialog
@onready var quarterly_dialog: QuarterlyDialog = $UI/QuarterlyDialog
@onready var toast: AchievementToast = $UI/AchievementToast
@onready var ticker_bar: NewsTickerBar = $UI/NewsTicker
@onready var vignette: FinaleVignette = $UI/FinaleVignette
@onready var end_screen: EndScreen = $UI/EndScreen


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	world.click_feedback.connect(_on_click_feedback)
	world.inspector_feedback.connect(_on_inspector_feedback)
	world.target_changed.connect(hud.set_target_active)
	world.scale_changed.connect(hud.show_scale)
	world.vantage_changed.connect(_on_vantage_changed)
	world.ascent_started.connect(_on_ascent_started)
	world.ascent_finished.connect(_on_ascent_finished)
	offline_dialog.closed.connect(_on_dialog_closed)
	quarterly_dialog.closed.connect(_on_dialog_closed)
	GameManager.landmark_reached.connect(_on_landmark_reached)
	GameManager.quarterly_report.connect(_on_quarterly_report)
	GameManager.game_finished.connect(_on_game_finished)
	end_screen.faded = [
		hud, $UI/EventPanel as CanvasItem, $UI/ShopPanel as CanvasItem, ticker_bar, toast, floating
	]
	end_screen.viewing_changed.connect(_on_end_viewing_changed)
	end_screen.new_game_requested.connect(_on_new_game_requested)
	if EgoBenchmark.requested(args):
		_start_benchmark(args)
	else:
		GameManager.ensure_started()
		if GameManager.is_running() and GameManager.session.wants_offline_dialog():
			show_offline_dialog(GameManager.session.offline)
	# Spätere Starts (z. B. erneutes Laden) zeigen den Dialog ebenfalls.
	GameManager.session_started.connect(_on_session_started)
	# Lange Pausen während der Partie (Ruhezustand) zeigen den Dialog ebenfalls.
	GameManager.offline_applied.connect(_on_offline_applied)
	_on_vantage_changed(world.rig.vantage)
	_show_end_if_finished()


## Zeigt den Dialog „Während du weg warst“; die Welt nimmt solange keine Klicks an.
func show_offline_dialog(r: Simulation.OfflineResult) -> void:
	world.input_enabled = false
	world.rig.stop_look()
	offline_dialog.show_result(r, GameManager.defs, GameManager.number_format)


func _start_benchmark(args: PackedStringArray) -> void:
	if not GameManager.is_running():
		GameManager.start_new(false)
	world.sync(true)
	var banner: Label = Label.new()
	banner.name = "BenchmarkBanner"
	banner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	banner.add_theme_font_size_override("font_size", 20)
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	banner.add_theme_constant_override("outline_size", 6)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	$UI.add_child(banner)
	benchmark = EgoBenchmark.new()
	benchmark.name = "EgoBenchmark"
	benchmark.configure(args)
	benchmark.world = world
	benchmark.banner = banner
	world.input_enabled = false
	add_child(benchmark)


func _on_session_started(offline: Simulation.OfflineResult) -> void:
	if benchmark == null and GameManager.session.wants_offline_dialog():
		show_offline_dialog(offline)
	_show_end_if_finished()


## Ein bereits beendetes Spiel (geladen) zeigt gleich den Abschlussbericht, ein laufendes
## blendet die Endsequenz aus (z. B. nach „Neue Partie“).
func _show_end_if_finished() -> void:
	if benchmark != null or not GameManager.is_running():
		return
	if GameManager.session.is_finished():
		if not end_screen.visible:
			_block_world()
			end_screen.show_report()
	elif end_screen.visible:
		end_screen.reset()
		_on_dialog_closed()


## Der letzte Baum ist gefallen: Endsequenz in der Ego-Sicht (Stille, dann Bericht).
func _on_game_finished() -> void:
	if benchmark != null:
		return
	quarterly_dialog.close()
	_pending_report = null
	_block_world()
	end_screen.start_sequence()


func _on_end_viewing_changed(viewing: bool) -> void:
	world.input_enabled = viewing
	if not viewing:
		world.rig.stop_look()


func _on_new_game_requested() -> void:
	GameManager.start_new_player_game()
	end_screen.reset()
	_on_dialog_closed()


func _block_world() -> void:
	world.input_enabled = false
	world.rig.stop_look()


func _on_offline_applied(offline: Simulation.OfflineResult) -> void:
	if benchmark == null and GameManager.session.wants_offline_dialog():
		show_offline_dialog(offline)


## Zeigt einen Quartalsbericht; die Welt nimmt solange keine Klicks an. Ist der Dialog
## „Während du weg warst“ offen, wartet der Bericht, bis er geschlossen ist.
func show_quarterly_report(report: QuarterlyReport) -> void:
	if offline_dialog.visible:
		_pending_report = report
		return
	world.input_enabled = false
	world.rig.stop_look()
	quarterly_dialog.show_report(report)


func _on_quarterly_report(report: QuarterlyReport) -> void:
	if benchmark == null:
		show_quarterly_report(report)


func _on_landmark_reached(landmark: Defs.LandmarkDef) -> void:
	if benchmark == null:
		toast.enqueue(landmark)


func _on_dialog_closed() -> void:
	if _pending_report != null and not offline_dialog.visible:
		var report: QuarterlyReport = _pending_report
		_pending_report = null
		show_quarterly_report(report)
		return
	world.input_enabled = (
		benchmark == null
		and not offline_dialog.visible
		and not quarterly_dialog.visible
		and not end_screen.visible
	)


func _on_vantage_changed(vp: VantagePoint) -> void:
	if vp != null:
		hud.set_controls_hint(vp.hint_key)


func _on_ascent_started(vp: VantagePoint) -> void:
	hud.show_ascent(vp.name_key)


func _on_ascent_finished(_vp: VantagePoint) -> void:
	hud.show_ascent("")


func _on_click_feedback(world_pos: Vector3, money: float, trees: float) -> void:
	var fmt: NumberFormat = GameManager.number_format
	if money > 0.0:
		floating.spawn(world_pos, "+" + fmt.money(money), ICON_CAPITAL, COLOR_MONEY)
	else:
		floating.spawn(world_pos, "+" + fmt.number(trees), ICON_TREE, COLOR_EVENT)


func _on_inspector_feedback(world_pos: Vector3) -> void:
	floating.spawn(world_pos, tr("EVENT_INSPECTOR_DONE"), ICON_INSPECTOR, COLOR_EVENT)

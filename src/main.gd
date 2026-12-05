extends Node
## Hauptszene: startet die Partie (Spielstand laden, Offline nachrechnen) und verbindet
## Welt und UI (HUD, Ereignisse, schwebende Zahlen, Dialog „Während du weg warst“,
## Kettenzug-Finale, Endsequenz mit Abschlussbericht).
## Die Spiellogik liegt im GameManager bzw. in src/core/.
##
## Startargument `-- --benchmark`: Ego-Benchmark auf einem neuen Spiel ohne Speichern
## (siehe [EgoBenchmark]); der Spielstand des Spielers wird dabei nie geladen oder geschrieben.
##
## Maus (M5.5, Konzept 2.1): Im Spiel ist sie immer gefangen (Umsehen ohne Taste); frei ist
## sie nur, solange ein Dialog, das Menü (Esc), die Wachstumsstrategie (Tab), das Klemmbrett
## (O), das Fahrzeug-Rad (R), die Dienstreise (T) oder das Debug-Menü offen ist bzw. das
## Fenster keinen Fokus hat.
## Cartoon-HUD (M5.5 Teil 5, Konzept 8.2): Kontext-Hinweise aus [HudModel], Kompass-Marken,
## Höhe und Tempo im Fahrzeug; Schnellkauf (Q), Ereignis-Aktion (F), Quartalsbericht als
## Toast mit Taste J (öffnet sich von selbst nur zu Fuß nach 5 s ohne Eingabe).
## Esc-Menü (M5.6b, [PauseMenu]): Weiterspielen, Speichern, Einstellungen, Zum Hauptmenü
## (speichert vorher), Beenden. Hauptmenü und Beenden übernimmt die Wurzel-Szene [App] über die
## Signale [signal main_menu_requested] und [signal quit_requested]; läuft die Spielszene allein
## (Tests, Werkzeuge), wechselt sie selbst nach `scenes/app.tscn`.

## Esc-Menü: zurück ins Hauptmenü (die Wurzel-Szene sichert und wechselt).
signal main_menu_requested
## Esc-Menü: Spiel beenden.
signal quit_requested

const ICON_CAPITAL: Texture2D = preload("res://assets/icons/capital.svg")
const ICON_TREE: Texture2D = preload("res://assets/icons/tree.svg")
const ICON_INSPECTOR: Texture2D = preload("res://assets/icons/inspector.svg")
const APP_SCENE: String = "res://scenes/app.tscn"
const COLOR_MONEY: Color = Color(1.0, 0.86, 0.45)
const COLOR_EVENT: Color = Color(0.62, 0.9, 0.55)
## Einführung nur, solange weniger als so viele Bäume gefallen sind (frische Partie).
const INTRO_MAX_FELLED: float = 1000.0
## Steuerungs-Zeile im Klemmbrett je Fortbewegung (die Hinweiszeile im HUD entfällt).
const CONTROLS_KEYS: Dictionary[String, String] = {
	"": "HUD_HINT_CONTROLS",
	"drive": "HUD_HINT_VEHICLE_DRIVE",
	"hover": "HUD_HINT_VEHICLE_HOVER",
	"wing": "HUD_HINT_VEHICLE_WING",
	"parachute": "HUD_HINT_PARACHUTE",
}

var benchmark: EgoBenchmark = null
## true: Die Partie beginnt dort, wo der Spieler im Kern steht (Basis oder Welt, B7). Die [App]
## setzt das; Werkzeuge und Tests, die diese Szene direkt starten, bleiben in der Welt.
var start_in_base: bool = false
## Fahrzeug-Rad (R) und Dienstreise (T), M5.5 Teil 3.
var vehicle_wheel: VehicleWheel = null
var travel_menu: FastTravelMenu = null
## Dialog „Konzession erneuern“ (Paket B12), geöffnet über [method show_concession_dialog].
var concession_dialog: ConcessionDialog = null
## Klemmbrett „Kennzahlen“ (O), M5.5 Teil 5.
var overview: ClipboardView = null
## Shop-Fenster am Ladentresen (M5.10 B3).
var shop_overlay: ShopOverlay = null
## Kartentisch-Fenster und Verdrahtung der Basis-Stationen (Paket B9).
var base_ui: BaseUi = null
## Bau-Modus (B) mit Hotbar, Ghost und Werks-Karte, M5.9 Paket UI.
var build: BuildUi = null
## Inventar (I), Rezeptbuch (U) und Gegenstands-Leiste (Playtest W4/W6).
var info: InfoUi = null
## Aufgabenliste der ersten Kette samt Weltpfeil (Fabrik-Umbau Paket B).
var tasks: FactoryTaskList = null
var endless_panel: EndlessPanel = null
var hr_panel: HrPanel = null
## Große Karte (M) und Minimap (M6 Teil 4).
var map_ui: MapUi = null
## Quartalsbericht, der wartet, bis der Offline-Dialog geschlossen ist.
var _pending_report: QuarterlyReport = null
## Quartalsbericht, der als Toast angekündigt ist und auf J wartet (null = keiner).
var _ready_report: QuarterlyReport = null
## Sekunden ohne Eingabe (für das selbsttätige Öffnen des Berichts).
var _idle_s: float = 0.0
## Kompass nur jedes zweite Bild neu (spart Rechenzeit).
var _compass_frame: int = 0
## false, solange das Fenster keinen Fokus hat (dann bleibt die Maus frei).
var _focused: bool = true
## Einführung (M5.5 Teil 6): gelaufene Strecke seit dem Start der Szene, letzte Position und ob
## die Wachstumsstrategie schon einmal offen war.
var _intro_walked: float = 0.0
var _intro_last: Vector2 = Vector2(NAN, NAN)
var _intro_tree_opened: bool = false

@onready var world: GameWorld = $World
@onready var hud: Hud = $UI/Hud
@onready var floating: FloatingNumbers = $UI/FloatingNumbers
@onready var offline_dialog: OfflineDialog = $UI/OfflineDialog
@onready var quarterly_dialog: QuarterlyDialog = $UI/QuarterlyDialog
@onready var toast: AchievementToast = $UI/AchievementToast
@onready var ticker_bar: TickerBubble = $UI/NewsTicker
@onready var vignette: FinaleVignette = $UI/FinaleVignette
@onready var end_screen: EndScreen = $UI/EndScreen
@onready var pause_menu: PauseMenu = $UI/PauseMenu
@onready var settings_menu: SettingsMenu = pause_menu.settings
@onready var tree_view: SkillTreeView = $UI/SkillTree
@onready var scene_host: SceneHost = $SceneHost
@onready var travel_fx: TravelFx = $UI/TravelFx


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	world.click_feedback.connect(_on_click_feedback)
	world.wood_felled.connect(_on_wood_felled)
	world.inspector_feedback.connect(_on_inspector_feedback)
	world.logs_feedback.connect(_on_logs_feedback)
	world.target_changed.connect(hud.set_target_active)
	world.chop_progress_changed.connect(hud.set_chop_progress)
	world.scale_changed.connect(hud.show_scale)
	world.missed.connect(_on_missed)
	tree_view.toggled.connect(_on_overlay_toggled)
	tree_view.can_open = _tree_allowed
	var debug_menu: DebugMenu = get_node_or_null("UI/DebugMenu") as DebugMenu
	if debug_menu != null:
		debug_menu.world_requested.connect(world.debug_action)
	get_node("UI").add_child(FpsOverlay.new())
	offline_dialog.closed.connect(_on_dialog_closed)
	quarterly_dialog.closed.connect(_on_dialog_closed)
	GameManager.landmark_reached.connect(_on_landmark_reached)
	GameManager.quarterly_report.connect(_on_quarterly_report)
	GameManager.game_finished.connect(_on_game_finished)
	end_screen.faded = [
		hud, $UI/EventPanel as CanvasItem, tree_view as CanvasItem, ticker_bar, toast, floating
	]
	end_screen.viewing_changed.connect(_on_end_viewing_changed)
	end_screen.new_game_requested.connect(_on_new_game_requested)
	end_screen.continue_requested.connect(_on_continue_requested)
	pause_menu.can_open = _menu_allowed
	pause_menu.opened.connect(_block_world)
	pause_menu.closed.connect(_on_dialog_closed)
	pause_menu.save_requested.connect(save_game)
	pause_menu.main_menu_requested.connect(request_main_menu)
	pause_menu.quit_requested.connect(_on_quit_pressed)
	settings_menu.quality_changed.connect(world.apply_quality)
	world.interact.notice.connect(hud.flash_hint)
	_build_fleet_ui()
	_build_concession_dialog()
	_build_overview()
	_build_shop()
	base_ui = BaseUi.attach(
		self,
		$UI,
		scene_host,
		shop_overlay,
		_overlay_allowed,
		_block_world,
		_on_dialog_closed,
		hud.flash_hint
	)
	# Liste vor dem Bau-Modus einhängen: Werks-Karte und Dialoge liegen darüber.
	tasks = FactoryTaskList.attach(
		self, world, func() -> bool: return _any_dialog_open() or end_screen.visible
	)
	build = BuildUi.attach(self, world)
	tasks.watch(build.build)
	info = InfoUi.attach(self, world, build)
	AudioManager.attach(self, _any_dialog_open, world.rig.current_eye_height)
	AudioManager.forest_probe = scene_host.forest_share
	AudioManager.mood_probe = _music_flags
	if EgoBenchmark.requested(args):
		# Gemessen wird immer auf „Hoch“ (Werte in docs/RENDERING.md).
		_start_benchmark(args)
	else:
		apply_quality(GraphicsQuality.load_from(AudioManager.settings_path))
		BodyFxSetting.load_from(AudioManager.settings_path)
		GameManager.ensure_started()
		if GameManager.is_running() and GameManager.session.wants_offline_dialog():
			show_offline_dialog(GameManager.session.offline)
	# Spätere Starts (z. B. erneutes Laden) zeigen den Dialog ebenfalls.
	GameManager.session_started.connect(_on_session_started)
	# Lange Pausen während der Partie (Ruhezustand) zeigen den Dialog ebenfalls.
	GameManager.offline_applied.connect(_on_offline_applied)
	# Die Wachstumsstrategie startet geschlossen (Tab öffnet sie und befreit die Maus).
	tree_view.set_open(false)
	scene_host.setup(self, world, travel_fx)
	scene_host.place_changed.connect(_on_place_changed)
	scene_host.refused.connect(_on_travel_refused)
	scene_host.warp_finished.connect(_on_dialog_closed)
	if start_in_base and benchmark == null:
		scene_host.enable()
		if DisplayServer.get_name() != "headless":
			scene_host.begin_prewarm()
	_on_dialog_closed()
	_show_end_if_finished()


## Zeigt den Dialog „Während du weg warst“; die Welt nimmt solange keine Klicks an.
func show_offline_dialog(r: Simulation.OfflineResult) -> void:
	world.input_enabled = false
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
	elif offline_dialog.visible:
		# Ein Dialog der vorigen Partie (z. B. aus dem Finale) gilt nicht für die neue.
		offline_dialog.close()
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
	_ready_report = null
	_block_world()
	end_screen.start_sequence()


func _on_end_viewing_changed(viewing: bool) -> void:
	world.input_enabled = viewing


## Spielerposition und Welt in den Spielstand übernehmen (vor jedem Speichern von Hand).
func sync_before_save() -> void:
	if GameManager.is_running():
		world.sync()
		if scene_host.base != null:
			scene_host.base.report_body()


## Esc-Menü „Speichern“: sofort auf den aktiven Platz; Rückmeldung im Menü. OK oder Fehler.
func save_game() -> Error:
	sync_before_save()
	var err: Error = GameManager.save_now()
	if err == OK:
		var t: Dictionary = Time.get_time_dict_from_system()
		pause_menu.set_status(
			tr("PAUSE_SAVED") % [SaveManager.active_slot, t.get("hour", 0), t.get("minute", 0)]
		)
	else:
		pause_menu.set_status(tr("PAUSE_SAVE_FAILED"))
	return err


## Esc-Menü „Zum Hauptmenü“: Die Wurzel-Szene sichert und wechselt. Ohne sie (Spielszene allein
## gestartet) sichert die Szene selbst und lädt `scenes/app.tscn`.
func request_main_menu() -> void:
	if not main_menu_requested.get_connections().is_empty():
		main_menu_requested.emit()
		return
	process_mode = Node.PROCESS_MODE_DISABLED
	sync_before_save()
	GameManager.leave_to_menu()
	get_tree().change_scene_to_file.call_deferred(APP_SCENE)


func _on_quit_pressed() -> void:
	if not quit_requested.get_connections().is_empty():
		quit_requested.emit()
		return
	sync_before_save()
	GameManager.shutdown("quit")
	AudioManager.quit_tree(0)


func _on_new_game_requested() -> void:
	GameManager.start_new_player_game()
	end_screen.reset()
	_on_dialog_closed()


## „Weiterwirtschaften“: Endlos beginnt, die Endsequenz verschwindet, die Welt läuft weiter.
func _on_continue_requested() -> void:
	if GameManager.submit(GameCommand.continue_endless()).ok:
		end_screen.reset()
		_on_dialog_closed()


func _block_world() -> void:
	world.input_enabled = false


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
	quarterly_dialog.show_report(report)


## Ein Bericht liegt vor: Toast „Quartalsbericht liegt vor – J“ statt einer Unterbrechung
## (im Flug wäre das tödlich, Konzept 8.2).
func _on_quarterly_report(report: QuarterlyReport) -> void:
	if benchmark != null:
		return
	_ready_report = report
	toast.enqueue_notice("REPORT_READY", "REPORT_READY_DETAIL")


## Taste J: den angekündigten Bericht öffnen. true, wenn einer gezeigt wird.
func open_report() -> bool:
	if _ready_report == null:
		return false
	var report: QuarterlyReport = _ready_report
	_ready_report = null
	show_quarterly_report(report)
	return true


## Liegt ein Bericht bereit (Toast angekündigt, noch nicht geöffnet)?
func has_ready_report() -> bool:
	return _ready_report != null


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
		and not _concession_open()
		and (not end_screen.visible or end_screen.phase() == EndScreen.Phase.VIEWING)
		and not pause_menu.visible
		and not scene_host.busy()
		and not tree_view.is_open
		and not overview.is_open
		and not endless_panel.is_open
		and not hr_panel.is_open
		and not map_ui.view.is_open
		and not vehicle_wheel.visible
		and not travel_menu.visible
		and not shop_overlay.visible
		and not base_ui.blocks_world()
		and (build == null or not build.blocks_world())
		and (info == null or not info.blocks_world())
	)
	_update_hints()


func _exit_tree() -> void:
	AudioManager.detach(self)
	get_viewport().disable_3d = false


## Das Esc-Menü darf nicht über anderen Dialogen und nicht im Benchmark aufgehen;
## bei offener Wachstumsstrategie oder offenem Klemmbrett schließt Esc diese.
func _menu_allowed() -> bool:
	return (
		benchmark == null
		and not offline_dialog.visible
		and not quarterly_dialog.visible
		and not _concession_open()
		and not tree_view.is_open
		and not overview.is_open
		and not shop_overlay.visible
		and not base_ui.blocks_world()
		and not endless_panel.is_open
		and not hr_panel.is_open
		and not map_ui.view.is_open
		and not travel_menu.visible
		and not vehicle_wheel.visible
	)


## Wachstumsstrategie und Klemmbrett: nur im laufenden Spiel ohne andere Dialoge.
func _overlay_allowed() -> bool:
	return (
		_menu_allowed()
		and not pause_menu.visible
		and not vehicle_wheel.visible
		and not travel_menu.visible
		and GameManager.is_running()
		and (not end_screen.visible or end_screen.phase() == EndScreen.Phase.VIEWING)
	)


## true, solange ein Menü oder Dialog über der Welt liegt: Dann ist das Ego-Werkzeug aus
## (Paket Q, M8: die Axt ragte neben dem Klemmbrett ins Bild).
func menu_covers_world() -> bool:
	return (
		_any_dialog_open()
		or overview.is_open
		or endless_panel.is_open
		or hr_panel.is_open
		or map_ui.view.is_open
		or tree_view.is_open
		or shop_overlay.visible
		or base_ui.blocks_world()
		or vehicle_wheel.visible
		or travel_menu.visible
		or (build != null and build.active())
		or (info != null and info.blocks_world())
		or (end_screen.visible and end_screen.phase() != EndScreen.Phase.VIEWING)
	)


## Für die Musik: Shop offen, Bau-Modus, Fahrzeug oder Flug, Abspann ([MusicMood]).
func _music_flags() -> int:
	var flags: int = 0
	if shop_overlay.visible:
		flags |= MusicMood.FLAG_SHOP
	if build != null and build.active():
		flags |= MusicMood.FLAG_BUILD
	if not scene_host.in_base() and (world.rig.in_vehicle() or world.rig.is_flying()):
		flags |= MusicMood.FLAG_VEHICLE
	if end_screen.visible and end_screen.phase() >= EndScreen.Phase.REPORT:
		flags |= MusicMood.FLAG_CREDITS
	return flags


## Für die Musik (Fahrstuhlmusik in Dialogen und Menüs).
func _any_dialog_open() -> bool:
	return (
		offline_dialog.visible
		or quarterly_dialog.visible
		or _concession_open()
		or pause_menu.visible
	)


## Wachstumsstrategie (Tab) oder Klemmbrett (O) auf/zu: Maus frei bzw. wieder gefangen, die
## Welt ruht solange.
## Grafik-Stufe auf Welt und Einstellungsmenü übertragen (ohne zu speichern).
func apply_quality(q: GraphicsQuality) -> void:
	settings_menu.set_quality(q)
	world.apply_quality(q)


func _on_overlay_toggled(_open: bool) -> void:
	_intro_tree_opened = _intro_tree_opened or tree_view.is_open
	# Der Baum und die große Karte decken das ganze Bild ab: solange sie offen sind, wird die
	# 3D-Welt nicht gezeichnet (die Partie läuft weiter).
	get_viewport().disable_3d = tree_view.is_open or (map_ui != null and map_ui.view.is_open)
	_on_dialog_closed()


func _build_overview() -> void:
	overview = ClipboardView.new()
	$UI.add_child(overview)
	overview.can_open = _overlay_allowed
	overview.toggled.connect(_on_overlay_toggled)
	hud.tree_pressed.connect(_on_hud_tree_pressed)
	hud.overview_pressed.connect(_on_hud_overview_pressed)
	endless_panel = EndlessPanel.new()
	$UI.add_child(endless_panel)
	endless_panel.can_open = _overlay_allowed
	endless_panel.toggled.connect(_on_overlay_toggled)
	hud.endless_pressed.connect(_on_hud_endless_pressed)
	hr_panel = HrPanel.new()
	$UI.add_child(hr_panel)
	hr_panel.can_open = _overlay_allowed
	hr_panel.toggled.connect(_on_overlay_toggled)
	map_ui = MapUi.attach(self, world, hud, settings_menu)
	map_ui.view.can_open = _overlay_allowed
	map_ui.view.toggled.connect(_on_overlay_toggled)
	settings_menu.set_minimap(MapSettings.load_minimap(AudioManager.settings_path))
	map_ui.set_minimap_visible(settings_menu.minimap_on and benchmark == null)
	GameManager.endless_changed.connect(_on_endless_changed)
	hud.settings_pressed.connect(_on_hud_settings_pressed)
	$UI.move_child(pause_menu, -1)


func _on_hud_tree_pressed() -> void:
	if _tree_allowed():
		tree_view.set_open(true)


## Skilltree (Tab): erst nach der Freischaltung (P1 war bezahlbar); davor eine kurze Meldung.
func _tree_allowed() -> bool:
	if not _overlay_allowed():
		return false
	if GameManager.session.state.progress.tree_unlocked:
		return true
	hud.flash_hint("HINT_TREE_LOCKED")
	return false


## Shop-Fenster am Tresen und der Händler-Reiter des Tab-Menüs (nur mit Bestell-Hotline).
func _build_shop() -> void:
	shop_overlay = ShopOverlay.new()
	$UI.add_child(shop_overlay)
	shop_overlay.can_open = _overlay_allowed
	shop_overlay.opened.connect(_block_world)
	shop_overlay.closed.connect(_on_dialog_closed)
	shop_overlay.window.result.connect(world.logs.trade.on_shop_result)
	world.interact.shop_requested.connect(shop_overlay.open)
	tree_view.toggled.connect(_apply_shop_tab)
	GameManager.purchased.connect(_apply_shop_tab)
	$UI.move_child(pause_menu, -1)


## „Händler“-Knopf des Tab-Menüs nur mit der Bestell-Hotline; ohne sie ist der Laden nur am
## Tresen erreichbar.
func _apply_shop_tab(_open: bool = true) -> void:
	var mb: Button = tree_view.find_child("Merchant", true, false) as Button
	if mb == null or not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	var hot: bool = ShopAccess.hotline(s.defs, s.state, s.state.player(GameManager.local_player()))
	mb.visible = hot
	if not hot:
		tree_view.set_merchant_open(false)


func _on_hud_overview_pressed() -> void:
	if _overlay_allowed():
		overview.set_open(true)


func _on_hud_endless_pressed() -> void:
	if _overlay_allowed():
		endless_panel.set_open(true)


## Neuer Endlos-Erfolg: Toast mit Name und Beschreibung (derselbe Kanal wie die Hinweis-Karten).
func _on_endless_changed(what: String, id: String) -> void:
	if what != "achievement":
		return
	var a: DefsEndless.AchievementDef = GameManager.defs.progress.endless.achievement(id)
	if a != null and benchmark == null:
		toast.enqueue_notice(a.name_key, a.desc_key)


func _on_hud_settings_pressed() -> void:
	if _menu_allowed() and not pause_menu.visible:
		pause_menu.open()


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		_idle_s = 0.0
	elif (
		event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0
	):
		_idle_s = 0.0


## Q (Schnellkauf), F (Ereignis-Aktion), J (Quartalsbericht). Q geht auch im offenen Baum.
func _unhandled_key_input(event: InputEvent) -> void:
	if not InputMap.has_action("quick_buy"):
		return
	if event.is_action_pressed("quick_buy", false, true):
		if world.input_enabled or tree_view.is_open:
			quick_buy()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("event_action", false, true):
		# F am Lager: Waren einlegen (vor der Ereignis-Aktion).
		if (
			world.input_enabled
			and not scene_host.in_base()
			and (world.interact.press_alt() or event_action())
		):
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("open_report", false, true):
		if world.input_enabled and open_report():
			get_viewport().set_input_as_handled()


## Schnellkauf (Q): den empfohlenen Knoten der Wachstumsstrategie kaufen. true bei Erfolg.
func quick_buy() -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished():
		return false
	var fmt: NumberFormat = GameManager.number_format
	var tree: SkillTree = GameManager.session.tree
	var id: String = tree.recommended(fmt)
	if id == "":
		return false
	if tree.status(id, fmt, false).state != SkillTree.State.AFFORDABLE:
		hud.flash_hint("HINT_QUICK_BUY_SAVE")
		return false
	if tree_view.is_open:
		return tree_view.buy_node(id)
	return GameManager.submit(GameCommand.buy_node(id, GameManager.session.shop.buy_mode)).ok


## Ereignis-Aktion (F): Widerstand beilegen, sonst den Umweltprüfer aus dem Fahrzeug per Funk
## bestechen. true, wenn etwas geschah.
func event_action() -> bool:
	if not GameManager.is_running():
		return false
	var e: GameSession.EventStatus = GameManager.session.events()
	if e.has_resistance() and e.resistance_affordable:
		return GameManager.submit(GameCommand.pay_resistance()).ok
	if e.inspector_visible and world.rig.in_vehicle():
		if GameManager.submit(GameCommand.bribe()).ok:
			_on_inspector_feedback(world.inspector.feedback_position())
			return true
	return false


func _on_missed() -> void:
	hud.flash_hint("HINT_NO_TARGET")


func _process(delta: float) -> void:
	_update_mouse()
	world.rig.tool_covered = menu_covers_world()
	_update_hints()
	_compass_frame += 1
	if _compass_frame % 2 == 0:
		_update_compass()
	_idle_s += delta
	# Gehaltene Maustaste (Fällen) oder Bewegungstaste zählt als Eingabe.
	if (
		Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		or Input.is_action_pressed("move_forward")
		or Input.is_action_pressed("move_back")
		or Input.is_action_pressed("move_left")
		or Input.is_action_pressed("move_right")
	):
		_idle_s = 0.0
	if (
		_ready_report != null
		and world.input_enabled
		and HudModel.report_auto_open(
			world.fleet.control_mode() == "walk", _idle_s, build != null and build.active()
		)
	):
		open_report()


# --- Fuhrpark-UI (M5.5 Teil 3) -------------------------------------------------------------


func _build_concession_dialog() -> void:
	concession_dialog = ConcessionDialog.new()
	concession_dialog.name = "ConcessionDialog"
	$UI.add_child(concession_dialog)
	concession_dialog.closed.connect(_on_dialog_closed)
	GameManager.world_reset.connect(_on_world_reset)


func _concession_open() -> bool:
	return concession_dialog != null and concession_dialog.visible


## Zeigt das Angebot „Konzession erneuern“ für [param world_id] ("" = aktive Welt). Eingang für
## den Kartentisch (B9); das Ergebnis erscheint, sobald das Ereignis `world_reset` eintrifft.
func show_concession_dialog(world_id: String = "") -> void:
	if not GameManager.is_running() or concession_dialog == null:
		return
	world.input_enabled = false
	concession_dialog.show_offer(
		world_id if world_id != "" else GameManager.session.state.active_world
	)


func _on_world_reset(event: Dictionary) -> void:
	if benchmark == null:
		world.input_enabled = false
		concession_dialog.show_done(event)


func _build_fleet_ui() -> void:
	vehicle_wheel = VehicleWheel.new()
	$UI.add_child(vehicle_wheel)
	vehicle_wheel.can_open = _fleet_ui_allowed
	vehicle_wheel.opened.connect(_block_world)
	vehicle_wheel.closed.connect(_on_dialog_closed)
	vehicle_wheel.chosen.connect(_on_vehicle_chosen)
	travel_menu = FastTravelMenu.new()
	$UI.add_child(travel_menu)
	travel_menu.can_open = _travel_allowed
	travel_menu.has_office = world.fleet.has_office
	travel_menu.opened.connect(_block_world)
	travel_menu.closed.connect(_on_dialog_closed)
	travel_menu.travel.connect(_on_travel)
	world.fleet.notice.connect(_on_fleet_notice)
	# Das Esc-Menü bleibt die oberste Ebene.
	$UI.move_child(pause_menu, -1)


## Fahrzeug-Rad und Dienstreise nur im laufenden Spiel ohne andere Dialoge.
func _fleet_ui_allowed() -> bool:
	return (
		_menu_allowed()
		and not scene_host.in_base()
		and world.input_enabled
		and not pause_menu.visible
		and GameManager.is_running()
		and not GameManager.session.is_finished()
	)


func _travel_allowed() -> bool:
	if not _fleet_ui_allowed():
		return false
	if not world.fleet.on_ground():
		hud.flash_hint("HINT_NO_TRAVEL_IN_FLIGHT")
		return false
	return true


func _on_vehicle_chosen(id: String) -> void:
	world.fleet.request_vehicle(id)


func _on_travel(dest: String) -> void:
	world.fleet.fast_travel(dest)


func _on_fleet_notice(key: String, arg_key: String) -> void:
	if arg_key == "":
		hud.flash_hint(key)
	else:
		hud.flash_hint(tr(key) % tr(arg_key))


## Gelaufene Strecke zu Fuß für die Einführung (Sprünge über 20 m je Bild = Teleport, zählen
## nicht).
func _intro_walk() -> float:
	var pw: PackedFloat64Array = world.player_world()
	var p: Vector2 = Vector2(pw[0], pw[1])
	if not is_nan(_intro_last.x):
		var d: float = p.distance_to(_intro_last)
		if d < 20.0:
			_intro_walked += d
	_intro_last = p
	return _intro_walked


## Kontext-Hinweis ([HudModel]), Steuerungs-Zeile im Klemmbrett, Höhe/Tempo im Fahrzeug.
func _update_hints() -> void:
	if scene_host.in_base():
		_update_base_hints()
		return
	# Zu Fuß heißt die Steuerungsart in HudModel "" (FleetControl: "walk").
	var mode: String = world.fleet.control_mode().replace("walk", "")
	overview.controls_key = CONTROLS_KEYS.get(mode, "HUD_HINT_CONTROLS")
	var s: HudModel.Situation = HudModel.Situation.new()
	s.control_mode = mode
	# Einsteigen, Aufheben, Verkaufen … stehen neben dem Fadenkreuz ([Interaction], Playtest-
	# Runde 2); unten bleiben Fahrzeug-, Ereignis- und Einführungs-Hinweise.
	var in_build: bool = build != null and build.active()
	hud.set_interaction(
		world.interact.prompt if world.input_enabled and not in_build else Interaction.Prompt.new()
	)
	s.near_vehicle_key = ""
	if GameManager.is_running() and world.input_enabled:
		var e: GameSession.EventStatus = GameManager.session.events()
		s.inspector_visible = e.inspector_visible
		s.inspector_in_reach = e.inspector_visible and world.inspector_in_reach()
		s.resistance_affordable = e.has_resistance() and e.resistance_affordable
		s.report_pending = _ready_report != null
		# Einführung nur in einer frischen Partie zu Fuß (nicht im Debug-Freiflug, nicht nach
		# Sprüngen per Checkpoint oder Debug-Menü).
		var fresh: bool = GameManager.session.state.felled < INTRO_MAX_FELLED
		s.play_time_s = (
			GameManager.session.state.play_time_s if fresh and not world.rig.is_flying() else INF
		)
		s.walked_m = _intro_walk()
		s.strikes = world.strikes
		s.tree_opened = _intro_tree_opened
		s.tree_unlocked = GameManager.session.state.progress.tree_unlocked
		var me_h: PlayerState = GameManager.session.state.player(GameManager.local_player())
		s.stand_placeable = (
			me_h != null
			and (
				Character.base_mods(GameManager.defs, GameManager.session.state, me_h).f(
					DefsProgress.FX_MOBILE_STAND
				)
				> 0.0
			)
			and not ShopAccess.stand_pos(GameManager.session.state).is_finite()
		)
		s.target_in_reach = world.target_active()
		s.build_hint = tasks != null and tasks.build_hint()
	var show_hint: bool = world.input_enabled and not _gym_using() and not in_build
	if _gym_using():
		hud.hide_hint_now()
	else:
		hud.set_context(HudModel.context_hint(s) if show_hint else HudModel.Hint.new())
	var vm: VehicleMotion = world.rig.vehicle
	if vm == null:
		hud.set_vehicle_readout("")
		return
	var fmt: NumberFormat = GameManager.number_format
	var kmh: String = fmt.integer(vm.ground_speed() * 3.6)
	if vm.mode == VehicleMotion.Mode.DRIVE:
		hud.set_vehicle_readout(tr("HUD_VEHICLE_SPEED") % kmh)
		return
	var h: float = maxf(vm.height_agl(), 0.0)
	h = roundf(h) if h < 1000.0 else roundf(h / 100.0) * 100.0
	hud.set_vehicle_readout(tr("HUD_VEHICLE_READOUT") % [fmt.distance(h), kmh])


## Hinweise in der Basis: nur der Teleporter-Hinweis, kein Welt-Zustand (B7).
func _update_base_hints() -> void:
	overview.controls_key = CONTROLS_KEYS[""]
	hud.set_interaction(Interaction.Prompt.new())
	hud.set_vehicle_readout("")
	hud.minimap().visible = false
	var h: HudModel.Hint = HudModel.Hint.new()
	var st: BaseStations = scene_host.base.stations if scene_host.base != null else null
	if st != null and world.input_enabled and not scene_host.busy():
		hud.set_interaction(st.prompt)
	if _gym_using() or (st != null and st.hand_busy()):
		hud.hide_hint_now()
	elif world.input_enabled and not scene_host.busy():
		h.key = scene_host.base_hint()
	hud.set_context(h)


## Trainiert der Spieler gerade an einem Gym-Gerät (Basis, Paket B9)?
func _gym_using() -> bool:
	return (
		scene_host != null
		and scene_host.base != null
		and scene_host.base.stations != null
		and scene_host.base.stations.gym_using()
	)


## Der Spieler wechselt zwischen Basis und Welt: Kompass nur in der Welt, Hinweise neu.
func _on_place_changed(place: String) -> void:
	var in_world: bool = place == SceneHost.PLACE_WORLD
	hud.compass().visible = in_world
	hud.minimap().visible = in_world and settings_menu.minimap_on and benchmark == null
	# Bauen geht nur in der Basis (B8); in der Welt hat der Bau-Modus keinen Ort.
	build.build.bind_space(
		scene_host.base.build_space() if not in_world and scene_host.base != null else null
	)
	_update_hints()


## Reisewunsch abgelehnt: kurzer Hinweis je Grund.
func _on_travel_refused(reason: String) -> void:
	match reason:
		"flight":
			hud.flash_hint("HINT_NO_TRAVEL_IN_FLIGHT")
		TravelCommand.CARRYING:
			hud.flash_hint("HINT_TRAVEL_CARRYING")
		TravelCommand.SAME_PLACE:
			pass
		_:
			hud.flash_hint("HINT_TRAVEL_REFUSED")


## Kompass-Leiste: Blickrichtung der Kamera, Basislager, Feldbüro, eigenes Fahrzeug (das
## zuletzt gekaufte, in dem man nicht sitzt), nächste Rodungsfront, Umweltprüfer.
func _update_compass() -> void:
	if not GameManager.is_running() or scene_host.in_base():
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var heading: float = CompassMath.heading_of(-cam.global_transform.basis.z)
	var pw: PackedFloat64Array = world.player_world()
	var player: Vector2 = Vector2(pw[0], pw[1])
	var st: GameState = GameManager.session.state
	var targets: Dictionary[String, Vector2] = {HudModel.MARK_BASE: Vector2.ZERO}
	targets[HudModel.MARK_OFFICE] = world.fleet_view.office_position()
	var veh_icon: String = "vehicle_pickup"
	for i: int in range(st.fleet_owned.size() - 1, -1, -1):
		var id: String = st.fleet_owned[i]
		if id == world.rig.vehicle_id:
			continue
		var at: PackedFloat64Array = world.fleet_view.parked_or_default(st, id)
		targets[HudModel.MARK_VEHICLE] = Vector2(at[0], at[1])
		var n: SkillTree.SkillNode = GameManager.session.tree.node(id)
		veh_icon = (
			n.icon_ids[0]
			if n != null and SkillIcons.named(n.icon_ids[0]) != null
			else ("vehicle_pickup")
		)
		break
	var rho: float = minf(world.renderer.clear_radius, world.renderer.pattern.max_effective_radius)
	targets[HudModel.MARK_FRONT] = CompassMath.front_point(player, rho)
	var me: PlayerState = st.player(GameManager.local_player())
	if me != null and GameManager.defs.hand_logs.enabled:
		var service: bool = _has_carriers(st)
		if HudModel.trader_marker_wanted(me.logs.size(), me.truck_logs.size(), service):
			targets[HudModel.MARK_TRADER] = GameManager.defs.hand_logs.trader
	if world.inspector.visible:
		var ip: Vector3 = world.inspector.feedback_position()
		targets[HudModel.MARK_INSPECTOR] = Vector2(
			world.origin.world_x(ip), world.origin.world_z(ip)
		)
	var sh: DefsProgress.ShopAccessDef = GameManager.defs.progress.shop_access
	targets[HudModel.MARK_SHOP] = sh.counter
	var stand_at: Vector2 = ShopAccess.stand_pos(st)
	if stand_at.is_finite() and stand_at.distance_to(player) < sh.counter.distance_to(player):
		targets[HudModel.MARK_SHOP] = stand_at
	hud.update_compass(heading, player, targets, CompassMath.front_distance(player, rho), veh_icon)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_focused = true


## Fängt die Maus, solange die Welt Eingaben annimmt (siehe Klassenbeschreibung).
func _update_mouse() -> void:
	var debug_menu: DebugMenu = get_node_or_null("UI/DebugMenu") as DebugMenu
	var debug_open: bool = debug_menu != null and debug_menu.is_open()
	var want: bool = world.input_enabled and _focused and not debug_open and benchmark == null
	# Gym-Minigames brauchen den Mauszeiger (Klicks auf Ziele).
	want = want and not _gym_using()
	var mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


## true, solange die Maus im Spiel gefangen sein soll (für Tests).
func wants_captured_mouse() -> bool:
	var debug_menu: DebugMenu = get_node_or_null("UI/DebugMenu") as DebugMenu
	var debug_open: bool = debug_menu != null and debug_menu.is_open()
	return world.input_enabled and not debug_open and benchmark == null and not _gym_using()


func _on_click_feedback(world_pos: Vector3, money: float, trees: float) -> void:
	hud.pulse_crosshair()
	# Nur Zahlen über der Anzeigeschwelle schweben (keine Kerben-Bruchteile wie „+0,00392“).
	var text: String = GameManager.number_format.click_gain(money, trees)
	if text == "":
		return
	var is_money: bool = money >= NumberFormat.FLOAT_MIN_MONEY
	floating.spawn(
		world_pos,
		text,
		ICON_CAPITAL if is_money else ICON_TREE,
		COLOR_MONEY if is_money else COLOR_EVENT
	)


## Ein Baum ist gefallen: Holzwert und Klasse (kompakte Welt, Konzept 0d.3).
func _on_wood_felled(world_pos: Vector3, fm: float, class_key: String) -> void:
	var fmt: NumberFormat = GameManager.number_format
	var label: String = tr(class_key) if class_key != "" else ""
	floating.spawn(world_pos, tr("WOOD_FELLED") % [fmt.number(fm), label], ICON_TREE, COLOR_EVENT)


## Abholer angeheuert (nur dann ist Selbst-Tragen freiwillig, `docs/FORTSCHRITT.md` 6).
func _has_carriers(st: GameState) -> bool:
	for n: Variant in st.progress.piles.crews.values():
		if (n as int) > 0:
			return true
	return false


## Handholz (M5.7 Teil 2): Verkauf zeigt den Erlös über dem Händlerstand, Aufheben die Zahl der
## Stämme.
func _on_logs_feedback(what: String, count: int, money: float, world_pos: Vector3) -> void:
	var fmt: NumberFormat = GameManager.number_format
	match what:
		"sell":
			floating.spawn(world_pos, "+" + fmt.money(money), ICON_CAPITAL, COLOR_MONEY)
		"pickup":
			floating.spawn(world_pos, tr("LOGS_PICKED_UP") % count, ICON_TREE, COLOR_EVENT)
		"truck":
			hud.flash_hint("HINT_LOGS_TRUCK")
		"intake_fed":
			floating.spawn(world_pos, tr("INTAKE_FED") % count, ICON_TREE, COLOR_EVENT)
		"intake":
			var line: String = tr("INTAKE_HAND_IN_DONE") % count
			if money > 0.0:
				line += " (+" + fmt.money(money) + ")"
			floating.spawn(world_pos, line, ICON_TREE, COLOR_EVENT)
		"sale_point":
			floating.spawn(
				world_pos,
				tr("SELL_POINT_SOLD") % [fmt.money(money), count],
				ICON_CAPITAL,
				COLOR_MONEY
			)
	hud.refresh_carry()


func _on_inspector_feedback(world_pos: Vector3) -> void:
	floating.spawn(world_pos, tr("EVENT_INSPECTOR_DONE"), ICON_INSPECTOR, COLOR_EVENT)

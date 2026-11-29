extends Node
## Smoke-Test (Plan 4.2 Schritt 6, M2 Schritt 6): startet die echte Hauptszene headless
## und spielt sie an. Jede Prüfung schreibt eine Zeile "SMOKE: ..."; Fehler stehen als
## "SMOKE FEHLER: ..." im Log, der Exit-Code ist dann 1.
##
## Ablauf: Spiel startet (mit eigenem Spielstand-Pfad, nie dem des Spielers) -> ca. 600
## Frames -> Baum per Picking fällen -> P1 über das Shop-Panel kaufen -> Ticks in Echtzeit
## -> speichern -> laden -> Debug-Menü (F3, Geld, Vorspulen, Aufstiegsstufe, Checkpoint P3,
## zurück zum Spielstand) -> Telemetrie-CSV prüfen -> Durchlauf bis P4 über die echte
## Spiellogik ([PlaythroughBot]) -> Spielende per Debug-Zeitraffer.
##
## Aufruf: godot --headless --audio-driver Dummy res://tools/smoke_test.tscn

const MAIN: PackedScene = preload("res://scenes/main.tscn")
const SMOKE_DIR: String = "user://smoke"
const WARMUP_FRAMES: int = 600
## Abnahme M2: P4 muss in dieser Spielzeit erreichbar sein (Bot mit einfacher Strategie).
const P4_MAX_S: float = 90.0 * 60.0

var _fails: int = 0
var _main: Node = null
var _world: GameWorld = null


func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	await _run()
	_cleanup()
	print(
		(
			"SMOKE ERGEBNIS: %s, %d Fehler, Laufzeit %.1f s"
			% [
				"bestanden" if _fails == 0 else "FEHLGESCHLAGEN",
				_fails,
				(Time.get_ticks_msec() - started) / 1000.0
			]
		)
	)
	get_tree().quit(0 if _fails == 0 else 1)


func _run() -> void:
	_prepare_dirs()
	if not await _step_start():
		return
	await _step_pick()
	_step_buy_p1()
	await _step_tick()
	var saved: GameState = _step_save()
	_step_load(saved)
	await _step_debug_menu()
	_step_telemetry()
	_step_playthrough()
	await _step_ascent()
	await _step_game_end()


# --- Schritte ----------------------------------------------------------------------------


func _step_start() -> bool:
	_main = MAIN.instantiate()
	add_child(_main)
	await get_tree().process_frame
	_world = _main.get_node("World") as GameWorld
	if not _check(GameManager.is_running(), "Partie läuft nach dem Start"):
		return false
	_check(GameManager.persist and GameManager.player_game, "Spielstand-Partie (Smoke-Pfad)")
	for i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	var trees: int = _world.renderer.tree_count()
	_check(trees > 20000, "Wald aufgebaut")
	_check(_world.rig.vantage != null and _world.rig.vantage.id == "foot", "Standort zu Fuß")
	_ok(
		(
			"Spiel startet: %d Bäume, Standort %s, %d Frames"
			% [trees, _world.rig.vantage.id, WARMUP_FRAMES]
		)
	)
	return true


func _step_pick() -> void:
	var target: int = _nearest_standing()
	var screen: Vector2 = _aim_at(target)
	var r: Array[Vector3] = _world.rig.ray(screen)
	var hit: ForestRenderer.Pick = _world.renderer.pick(r[0], r[1], _world.rig.vantage.reach)
	if hit.kind == ForestRenderer.PickKind.TREE:
		target = hit.tree
	_check(hit.kind == ForestRenderer.PickKind.TREE, "Strahl trifft einen Baum")
	var st: GameState = GameManager.session.state
	var capital_before: float = st.capital
	# K1 = 1/7 Baum je Klick: genau 7 Klicks (ohne Gleitkomma-Aufrunden), nach dem 6. steht
	# der Baum noch.
	var exact: float = 1.0 / GameManager.session.stats().click_trees
	var clicks: int = roundi(exact) if absf(exact - roundf(exact)) < 1e-6 else ceili(exact)
	var counted: int = 0
	for i: int in clicks:
		if i == clicks - 1:
			_check(_world.renderer.clearing.is_standing(target), "vor dem letzten Klick steht er")
		if _world.click_at(screen):
			counted += 1
		await get_tree().process_frame
	_check(counted == clicks, "jeder Klick zählt (%d/%d)" % [counted, clicks])
	_check(not _world.renderer.clearing.is_standing(target), "angeklickter Baum ist gefallen")
	_check(_world.effects.falling_count() >= 1, "Baum kippt sichtbar um (Fall-Animation)")
	_check(_world.rig.held_tool().is_swinging(), "Werkzeug schwingt beim Klick")
	_check(st.capital > capital_before, "Erlös verbucht")
	_ok(
		(
			"Baum %d per Picking gefällt: %d Klicks, Kapital %.2f -> %.2f"
			% [target, clicks, capital_before, st.capital]
		)
	)


func _step_buy_p1() -> void:
	var panel: ShopPanel = _main.find_child("ShopPanel", true, false) as ShopPanel
	var st: GameState = GameManager.session.state
	# Notfalls weiterklicken, bis P1 bezahlbar ist (Startkapital + Klicks reichen meist).
	var guard: int = 0
	while GameManager.session.shop.producer_row("p1").cost > st.capital and guard < 200:
		GameManager.click()
		guard += 1
	panel.refresh()
	var row: ShopProducerRow = panel.producer_view("p1")
	var buttons: Array[Node] = row.find_children("*", "Button", true, false) if row else []
	var button: Button = buttons[0] as Button if not buttons.is_empty() else null
	_check(button != null and not button.disabled, "Kauf-Button P1 aktiv")
	if button != null:
		button.pressed.emit()
	_check(st.get_bought("p1") == 1, "P1 gekauft")
	_ok("P1 über das Shop-Panel gekauft (Bestand %d)" % st.get_bought("p1"))


func _step_tick() -> void:
	var st: GameState = GameManager.session.state
	var t0: float = st.play_time_s
	var f0: float = st.felled
	var ticks: Array[int] = [0]
	var on_tick: Callable = func() -> void: ticks[0] += 1
	GameManager.ticked.connect(on_tick)
	await get_tree().create_timer(1.5).timeout
	GameManager.ticked.disconnect(on_tick)
	_check(st.play_time_s - t0 >= 1.0, "Spielzeit läuft in Echtzeit")
	_check(st.felled > f0, "Produktion fällt Bäume")
	_check(ticks[0] > 0, "Signal ticked")
	_ok(
		(
			"tickt: %.1f s Spielzeit, %.3f Bäume produziert, %d ticked-Signale"
			% [st.play_time_s - t0, st.felled - f0, ticks[0]]
		)
	)


func _step_save() -> GameState:
	var err: Error = GameManager.save_now()
	_check(err == OK, "Speichern OK")
	_check(SaveManager.has_save(), "Spielstand-Datei vorhanden")
	var st: GameState = GameManager.session.state
	_ok("speichert: %s" % ProjectSettings.globalize_path(SaveManager.store.path))
	return st.copy()


func _step_load(saved: GameState) -> void:
	_check(GameManager.start_from_save(), "Laden OK")
	var st: GameState = GameManager.session.state
	_check(st.get_bought("p1") == saved.get_bought("p1"), "Bestand P1 geladen")
	_check(st.clicks == saved.clicks, "Klicks geladen")
	_check(st.felled >= saved.felled - 1e-6, "Fortschritt geladen")
	_ok("lädt: P1 %d, %d Klicks, %.3f gefällt" % [st.get_bought("p1"), st.clicks, st.felled])


func _step_debug_menu() -> void:
	var menu: DebugMenu = _main.find_child("DebugMenu", true, false) as DebugMenu
	if not _check(menu != null, "Debug-Menü vorhanden (Debug-Build)"):
		return
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_F3
	ev.keycode = KEY_F3
	ev.pressed = true
	get_viewport().push_input(ev)
	await get_tree().process_frame
	_check(menu.is_open(), "F3 öffnet das Debug-Menü")
	var st: GameState = GameManager.session.state
	var cap: float = st.capital
	menu.press("money")
	_check(is_equal_approx(st.capital, maxf(cap, DebugTools.MIN_CAPITAL_BASE) * 10.0), "Geld ×10")
	var t0: float = st.play_time_s
	menu.press("skip_600")
	_check(absf(st.play_time_s - t0 - 600.0) < 1e-6, "10 min vorgespult")
	menu.press("next_stage")
	await get_tree().process_frame
	_check(_world.rig.vantage.id == "harvester_cabin", "Aufstiegsstufe 2: Harvester-Kabine")
	_check(not _world.rig.is_flying(), "Debug-Sprung ohne Kamerafahrt")
	menu.press("load_p3")
	await get_tree().process_frame
	var cp: GameState = GameManager.session.state
	_check(cp.get_bought("p3") >= 1 and cp.get_bought("p4") == 0, "Checkpoint P3 geladen")
	_check(not GameManager.persist, "Checkpoint-Partie speichert nicht")
	menu.press("back_to_save")
	var back: GameState = GameManager.session.state
	_check(back.get_bought("p3") == 0 and back.get_bought("p1") == 1, "Spielstand unberührt")
	menu.set_open(false)
	_ok(
		(
			"Debug-Menü: Geld ×10, +10 min, Aufstiegsstufe, Checkpoint P3 (%s), zurück"
			% menu.status_text()
		)
	)


func _step_telemetry() -> void:
	var path: String = GameManager.telemetry_path()
	if not _check(path != "" and FileAccess.file_exists(path), "Telemetrie-Datei vorhanden"):
		return
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.strip_edges().split("\n")
	_check(lines[0] == ",".join(TelemetryLog.HEADER), "Telemetrie-Kopfzeile")
	_check(text.contains(",session_start,new,"), "Telemetrie: Start")
	_check(text.contains(",purchase,producer:p1,"), "Telemetrie: Kauf P1")
	_check(text.contains(",debug,checkpoint:p3.json,"), "Telemetrie: Debug-Aktion")
	_ok("Telemetrie: %d Zeilen in %s" % [lines.size() - 1, ProjectSettings.globalize_path(path)])


## Aufstiegsfahrten im laufenden Spiel (M3 Teil A, erweitert in Teil D): alle Stufen von
## zu Fuß bis zur Orbitalstation nacheinander freischalten. Die Fahrten 1 -> 2 … 7 -> 8
## laufen in Echtzeit bis zum Ende (Hinweis an, Ziel-Standort, Augenhöhe, Hinweis aus); die
## Fahrt 8 -> 9 wird mit der Leertaste (Aktion skip_ascent) übersprungen, eine weitere
## Fahrt per Linksklick, ohne dass dabei ein Baum fällt.
func _step_ascent() -> void:
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	var th: PackedFloat64Array = GameManager.defs.zoom_thresholds()
	var hud: Hud = _main.find_child("Hud", true, false) as Hud
	st.felled = ForestMapping.felled_at_progress(0, 1.0, th)
	_world.sync(true)
	_check(_world.rig.vantage.id == VantagePoint.for_stage(0).id, "Aufstieg startet zu Fuß")
	var times: PackedStringArray = []
	for s: int in range(1, th.size()):
		st.felled = th[s - 1]
		_world.sync()
		var to: VantagePoint = VantagePoint.for_stage(s)
		if not _check(
			_world.rig.is_flying() and hud.is_ascent_shown(),
			"Aufstiegsfahrt zu %s beginnt mit Hinweis" % to.id
		):
			continue
		var t0: int = Time.get_ticks_msec()
		if s == th.size() - 1:
			# Letzte Fahrt: nach ein paar Bildern mit der Leertaste überspringen.
			for _i: int in 5:
				await get_tree().process_frame
			_press_action("skip_ascent")
			await get_tree().process_frame
			_check(not _world.rig.is_flying(), "Leertaste überspringt die Fahrt")
		while _world.rig.is_flying() and Time.get_ticks_msec() - t0 < 10000:
			await get_tree().process_frame
		var secs: float = (Time.get_ticks_msec() - t0) / 1000.0
		_check(not _world.rig.is_flying(), "Aufstiegsfahrt zu %s endet" % to.id)
		_check(_world.rig.vantage.id == to.id, "Aufstiegsstufe %d: %s" % [s + 1, to.id])
		_check(
			absf(_world.rig.current_eye_height() - to.eye_height) < 0.01 * to.eye_height,
			"Augenhöhe %s" % to.id
		)
		await get_tree().process_frame
		_check(not hud.is_ascent_shown(), "Hinweis nach der Fahrt zu %s weg" % to.id)
		var how: String = "Leertaste" if s == th.size() - 1 else "%.1f s" % secs
		times.append("%s %s" % [to.id, how])
	await _step_ascent_click_skip(hud)
	_ok("Aufstiegsfahrten bis zur Orbitalstation: %s; Klick überspringt" % ", ".join(times))


## Linksklick während einer Fahrt beendet sie, fällt aber nichts.
func _step_ascent_click_skip(hud: Hud) -> void:
	var st: GameState = GameManager.session.state
	var th: PackedFloat64Array = GameManager.defs.zoom_thresholds()
	st.felled = ForestMapping.felled_at_progress(1, 1.0, th)
	_world.sync(true)
	st.felled = th[1]
	_world.sync()
	_check(_world.rig.is_flying(), "Fahrt Kabine -> Hubsteiger beginnt")
	var felled_before: float = st.felled
	await get_tree().process_frame
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = get_viewport().get_visible_rect().size * 0.5
	click.global_position = click.position
	get_viewport().push_input(click)
	await get_tree().process_frame
	_check(not _world.rig.is_flying(), "Linksklick überspringt die Fahrt")
	_check(st.felled == felled_before, "Klick zum Überspringen fällt nichts")
	await get_tree().process_frame
	_check(not hud.is_ascent_shown(), "Hinweis nach dem Überspringen weg")
	_check(_world.rig.vantage.id == "lift", "nach dem Überspringen im Hubsteiger")


## Simuliert einen Tastendruck auf eine Input-Aktion (gedrückt und wieder losgelassen).
func _press_action(action: String) -> void:
	var down: InputEventAction = InputEventAction.new()
	down.action = action
	down.pressed = true
	get_viewport().push_input(down)
	var up: InputEventAction = InputEventAction.new()
	up.action = action
	up.pressed = false
	get_viewport().push_input(up)


func _step_playthrough() -> void:
	# Eigene Partie ohne Speichern; die Welt folgt dem Fortschritt (Standortwechsel).
	GameManager.start_new(false)
	var bot: PlaythroughBot = PlaythroughBot.new(GameManager.session)
	bot.max_time_s = P4_MAX_S
	var steps: Array[int] = [0]
	bot.on_step = func() -> void:
		steps[0] += 1
		if steps[0] % 30 == 0:
			_world.sync()
	var t_start: int = Time.get_ticks_msec()
	var reached: bool = bot.play_until_bought("p4")
	var st: GameState = GameManager.session.state
	_check(reached, "P4 in höchstens %d min Spielzeit erreicht" % roundi(P4_MAX_S / 60.0))
	var parts: PackedStringArray = []
	for id: String in ["p2", "p3", "p4"]:
		if bot.unlock_times.has(id):
			parts.append("%s nach %s" % [id.to_upper(), _mmss(bot.unlock_times[id])])
	_world.sync()
	_ok(
		(
			(
				"Durchlauf bis P4 (echte Spiellogik): %s; %d Käufe, längste Kaufpause %s, "
				+ "%d Prüfer, %d Widerstände, Fortschritt %.5f %%, Standort %s, %.1f s Rechenzeit"
			)
			% [
				", ".join(parts),
				bot.purchases,
				_mmss(bot.longest_gap_s),
				bot.inspector_bribes,
				bot.resistances_paid,
				GameManager.session.eco.progress(st) * 100.0,
				_world.rig.vantage.id,
				(Time.get_ticks_msec() - t_start) / 1000.0
			]
		)
	)


func _step_game_end() -> void:
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 50
	st.felled = GameManager.defs.target_trees - 5.0
	var finished: Array[int] = [0]
	var on_finished: Callable = func() -> void: finished[0] += 1
	GameManager.game_finished.connect(on_finished)
	GameManager.set_time_scale(100.0)
	var waited: float = 0.0
	while not GameManager.session.is_finished() and waited < 3.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	await get_tree().create_timer(0.25).timeout
	GameManager.game_finished.disconnect(on_finished)
	GameManager.set_time_scale(1.0)
	_check(GameManager.session.is_finished(), "Wald leer")
	_check(finished[0] == 1, "Spielende genau einmal gemeldet (%d)" % finished[0])
	_check(GameManager.click() == 0.0, "nach dem Ende fällt kein Klick mehr")
	_ok("Spielende per Debug-Zeitraffer ×100 nach %.2f s erreicht, genau einmal gemeldet" % waited)


# --- Hilfen ------------------------------------------------------------------------------


func _prepare_dirs() -> void:
	_remove_tree(SMOKE_DIR)
	DirAccess.make_dir_recursive_absolute(SMOKE_DIR)
	GameManager.stop()
	SaveManager.use_path(SMOKE_DIR.path_join("savegame.json"))
	GameManager.telemetry_dir = SMOKE_DIR.path_join("telemetry")
	GameManager.telemetry_enabled = true


func _cleanup() -> void:
	if _main != null:
		_main.queue_free()
	GameManager.stop()
	SaveManager.use_path(SaveManager.DEFAULT_PATH)
	GameManager.telemetry_dir = TelemetryLog.DEFAULT_DIR
	_remove_tree(SMOKE_DIR)


func _remove_tree(path: String) -> void:
	var d: DirAccess = DirAccess.open(path)
	if d == null:
		return
	for sub: String in d.get_directories():
		_remove_tree(path.path_join(sub))
	for f: String in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(path)


func _nearest_standing() -> int:
	var lay: ForestLayout = _world.renderer.layout
	var origin: Vector3 = _world.rig.global_position
	var best: int = -1
	var best_d: float = INF
	for id: int in lay.tree_count:
		if not _world.renderer.clearing.is_standing(id):
			continue
		var d: float = (lay.positions[id] - origin).length()
		if d < best_d:
			best_d = d
			best = id
	return best


func _aim_at(tree: int) -> Vector2:
	var cam: Camera3D = _world.rig.camera()
	var target: Vector3 = _world.renderer.layout.positions[tree] + Vector3(0.0, 1.7, 0.0)
	var d: Vector3 = target - cam.global_position
	_world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	return cam.get_viewport().get_visible_rect().size * 0.5


func _mmss(seconds: float) -> String:
	var s: int = roundi(seconds)
	return "%d:%02d" % [floori(s / 60.0), s % 60]


func _check(cond: bool, what: String) -> bool:
	if not cond:
		_fails += 1
		print("SMOKE FEHLER: %s" % what)
	return cond


func _ok(text: String) -> void:
	print("SMOKE: %s" % text)

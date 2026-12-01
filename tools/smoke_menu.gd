class_name SmokeMenu
extends RefCounted
## Smoke-Test-Schritte „Hauptmenü“ (M5.6b), ausgelagert aus tools/smoke_test.gd (gdlint:
## höchstens 1.000 Zeilen je Datei): Start über das Hauptmenü und der Weg Esc → Zum Hauptmenü →
## andere Partie → erste Partie laden, mit Leak-Prüfung (freigegebene Szene, Signalverbindungen).
## Nutzt die Prüf- und Eingabe-Hilfen des Smoke-Tests und setzt dessen `_main`/`_world` neu.

var smoke: Node
var app: App


func _init(p_smoke: Node) -> void:
	smoke = p_smoke
	app = smoke.get("_app") as App


func _c(cond: bool, what: String) -> bool:
	return smoke.call("_check", cond, what) as bool


func _done(text: String) -> void:
	smoke.call("_ok", text)


func _frame() -> void:
	await smoke.get_tree().process_frame


## Hauptmenü prüfen, Neues Spiel auf Platz 1 (leer: ohne Rückfrage), warten auf die Spielszene.
func start_from_title() -> bool:
	if not _c(app.screen() == App.SCREEN_TITLE, "Start im Hauptmenü"):
		return false
	var title: TitleScreen = app.title
	_c(not GameManager.is_running(), "Hauptmenü: noch keine Partie")
	_c(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Hauptmenü: Maus frei")
	_c(not title.button("Join").visible, "Hauptmenü: Spiel beitreten bis Koop ausgeblendet")
	_c(title.button("Load").disabled, "Hauptmenü: nichts zu laden")
	_c(AudioManager.is_menu(), "Ton: Hauptmenü angemeldet (Menümusik)")
	var baseline: Array[int] = [connections(GameManager), connections(AudioManager)]
	smoke.set("menu_baseline", baseline)
	title.button("New").pressed.emit()
	_c(title.slots_panel.visible, "Neues Spiel: Platzwahl offen")
	title.slots_panel.main_button(1).pressed.emit()
	if not await wait_for_screen(App.SCREEN_GAME):
		return _c(false, "Spielszene startet über das Hauptmenü")
	_done("Hauptmenü: Neues Spiel auf Platz 1 gestartet")
	return true


## Esc „Zum Hauptmenü“ (speichert, Spielszene frei, keine hängenden Verbindungen), Neues Spiel
## warnt vor dem Überschreiben von Platz 1, neues Spiel auf Platz 2, zurück und Platz 1 laden.
## Danach geht der Smoke-Test in der geladenen Partie weiter.
func roundtrip() -> void:
	var main: Node = smoke.get("_main") as Node
	var world: GameWorld = smoke.get("_world") as GameWorld
	var st: GameState = GameManager.session.state
	var felled: float = st.felled
	var p1: int = st.get_bought("p1")
	world.sync()
	var pos: Vector2 = Vector2(st.host().x, st.host().z)
	var pause: PauseMenu = main.find_child("PauseMenu", true, false) as PauseMenu
	smoke.call("_press_action", PauseMenu.ACTION_TOGGLE)
	await _frame()
	_c(pause.is_open(), "Esc-Menü offen")
	pause.button("MainMenu").pressed.emit()
	if not await wait_for_screen(App.SCREEN_TITLE):
		_c(false, "Zum Hauptmenü")
		return
	await _frame()
	_c(not is_instance_valid(main), "Spielszene freigegeben")
	_c(not GameManager.is_running(), "Partie beendet")
	var base: Array[int] = smoke.get("menu_baseline")
	var gm: int = connections(GameManager)
	var am: int = connections(AudioManager)
	_c(
		gm == base[0] and am == base[1],
		(
			"keine hängenden Signalverbindungen (GameManager %d/%d, AudioManager %d/%d)"
			% [gm, base[0], am, base[1]]
		)
	)
	_c(AudioManager.is_menu(), "Ton: zurück bei der Menümusik")
	var title: TitleScreen = app.title
	var info: SaveSlots.SlotInfo = SaveManager.slots.info(1, GameManager.defs)
	# Die Partie läuft im Esc-Menü weiter: gesichert ist mindestens der Stand von vorhin.
	_c(info.used and info.felled >= felled - 1e-6, "vor dem Wechsel gesichert")
	_c(not title.button("Load").disabled, "Platz 1 ladbar")
	# Neues Spiel: Platz 1 ist belegt -> Warnung statt Start; Platz 2 ist leer.
	title.button("New").pressed.emit()
	var panel: SaveSlotsPanel = title.slots_panel
	panel.main_button(1).pressed.emit()
	await _frame()
	_c(
		panel.armed_slot() == 1 and app.screen() == App.SCREEN_TITLE,
		"Neues Spiel warnt vor dem Überschreiben von Platz 1"
	)
	panel.main_button(2).pressed.emit()
	if not await wait_for_screen(App.SCREEN_GAME):
		_c(false, "neues Spiel auf Platz 2")
		return
	_c(
		SaveManager.active_slot == 2 and GameManager.session.state.felled == 0.0,
		"neues Spiel auf Platz 2"
	)
	for _i: int in 30:
		await _frame()
	(app.game.find_child("PauseMenu", true, false) as PauseMenu).button("MainMenu").pressed.emit()
	if not await wait_for_screen(App.SCREEN_TITLE):
		_c(false, "zweites Mal ins Hauptmenü")
		return
	app.title.button("Load").pressed.emit()
	panel = app.title.slots_panel
	_c(
		panel.info(1).used and panel.info(2).used and panel.detail_text(1).contains(":"),
		"Spiel laden: zwei Stände mit Datum"
	)
	panel.main_button(1).pressed.emit()
	if not await wait_for_screen(App.SCREEN_GAME):
		_c(false, "Platz 1 laden")
		return
	main = app.game
	world = main.get_node("World") as GameWorld
	smoke.set("_main", main)
	smoke.set("_world", world)
	for _i: int in 60:
		await _frame()
	var back: GameState = GameManager.session.state
	var pw: PackedFloat64Array = world.player_world()
	_c(SaveManager.active_slot == 1 and back.get_bought("p1") == p1, "Platz 1 geladen")
	_c(back.felled >= felled - 1e-6, "Fortschritt geladen")
	_c(Vector2(pw[0], pw[1]).distance_to(pos) < 0.05, "Spielerposition geladen")
	_c(main.call("wants_captured_mouse") as bool, "Maus wieder gefangen")
	_done(
		(
			"Hauptmenü: zurück, Warnung vor dem Überschreiben, Platz 2 neu, Platz 1 geladen"
			+ " (%.0f gefällt, P1 %d)" % [back.felled, p1]
		)
	)


## Wartet, bis die Wurzel-Szene den Bildschirm [param want] zeigt (höchstens 600 Bilder).
func wait_for_screen(want: String) -> bool:
	for _i: int in 600:
		if app.screen() == want and not app.is_busy():
			await _frame()
			return true
		await _frame()
	return false


## Summe aller Signalverbindungen eines Objekts (Leak-Prüfung beim Szenenwechsel).
static func connections(obj: Object) -> int:
	var n: int = 0
	for sig: Dictionary in obj.get_signal_list():
		n += obj.get_signal_connection_list(str(sig["name"])).size()
	return n

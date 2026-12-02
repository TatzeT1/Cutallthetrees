extends Node
## Smoke-Test (Plan 4.2 Schritt 6, M2 Schritt 6): startet das echte Spiel headless über das
## Hauptmenü (M5.6b: `scenes/app.tscn`, Neues Spiel auf Platz 1) und spielt es an. Jede
## Prüfung schreibt eine Zeile "SMOKE: ..."; Fehler stehen als "SMOKE FEHLER: ..." im Log, der
## Exit-Code ist dann 1.
##
## Ablauf (Ergänzung M4 Teil B): nach dem Durchlauf bis P4 Wahrzeichen-Erfolg mit Toast und
## Ticker-Meldung, Quartalsbericht-Fenster (per OK geschlossen), Baumarten-Zähler.
## Ergänzung M4 Teil C: Widerstände (Beginn mit Ticker-Meldung, Beilegen per Button, eine Art
## mit Ablaufzeit erledigt sich selbst) und am Schluss ein kompletter Durchlauf vom ersten
## Baum bis zum Spielende: Bot mit gieriger Kaufstrategie über die echte Spiellogik bis P10,
## dann das Kettenzug-Finale live in der Hauptszene im Zeitraffer (Übertakten per Button und
## Linksklick, eine Kettenriss), Endsequenz (Ausblenden, Stille) und Abschlussbericht,
## „Ebene betrachten“ und „Neue Partie“.
## Ergänzung M5.6b ([SmokeMenu]): nach Telemetrie per Esc „Zum Hauptmenü“ (Szene frei, keine
## hängenden Signalverbindungen), Neues Spiel warnt vor dem Überschreiben von Platz 1, neues
## Spiel auf Platz 2, wieder ins Hauptmenü und Platz 1 laden (Fortschritt und Position).
## Ablauf: Hauptmenü -> Neues Spiel (eigene Spielstand-Plätze, nie die des Spielers) -> ca. 600
## Frames -> hingehen und einen Baum in Reichweite fällen -> P1 in der Wachstumsstrategie
## kaufen (Tab, Klick auf den Knoten, Q-Schnellkauf; M5.5 Teil 5) -> Ticks in Echtzeit ->
## speichern -> laden (Spielerposition) -> Debug-Menü (F4,
## Geld, Vorspulen, Maßstabsstufe, Checkpoint P3, zurück zum Spielstand) -> Telemetrie-CSV
## prüfen -> Durchlauf bis P4 über die echte Spiellogik ([PlaythroughBot]) -> Satire,
## Widerstände -> freie Welt (M5.5 Teil 1: Laufen, Springen, Schlag ins Leere, Teleport an
## die Front und fällen, Freiflug, Rand der Konzession) -> Fuhrpark (M5.5 Teil 3: Pick-up
## über den Fuhrpark-Pfad kaufen, E einsteigen, fahren, aussteigen, Fahrzeug-Rad (R),
## Dienstreise (T), Motorton; Hubschrauber auf Gipfelhöhe; Kleinflugzeug starten, auf
## Gipfelhöhe steigen, Absprung am Fallschirm, zu Fuß landen und einen Baum fällen) ->
## kompletter Durchlauf bis zum Spielende (siehe oben).
##
## Aufruf: godot --headless --audio-driver Dummy res://tools/smoke_test.tscn

const APP: PackedScene = preload("res://scenes/app.tscn")
const SMOKE_DIR: String = "user://smoke"
const WARMUP_FRAMES: int = 600
## Abnahme M2: P4 muss in dieser Spielzeit erreichbar sein (Bot mit einfacher Strategie; seit
## M5.8 auf den Durchlauf von ≈ 20 h umgestellt, `docs/FORTSCHRITT.md` 1.2: P4 ≈ 5–6 h).
const P4_MAX_S: float = 7.0 * 3600.0
## Kompletter Durchlauf: Abbruch nach so viel Spielzeit (der gierige Bot braucht für die neue
## Leiter etwa so lange wie „ungeschickt“);
## Zeitraffer im Finale.
const FULL_RUN_MAX_S: float = 30.0 * 3600.0
const FINALE_TIME_SCALE: float = 20.0
## Fester Echtzeit-Schritt je Bild im Finale (60 Bilder/s) und Obergrenze der Bilder.
const FINALE_STEP_S: float = 1.0 / 60.0
const FINALE_MAX_STEPS: int = 60000

## Signalverbindungen von GameManager und AudioManager im Hauptmenü vor dem ersten Start
## (setzt [SmokeMenu]).
var menu_baseline: Array[int] = [0, 0]
var _fails: int = 0
var _app: App = null
var _main: Node = null
var _world: GameWorld = null
## Bestand P1 nach dem Kauf in der Wachstumsstrategie (Klick + Schnellkauf Q).
var _p1_bought: int = 1


func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	# Der Durchlauf-Bot baut kein Werk F3 (kommt mit dem Bau-Modus): alter Werkspfad (Paket D).
	GameManager.ensure_defs()
	GameManager.defs.factory3.active = false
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
	AudioManager.quit_tree(0 if _fails == 0 else 1)


func _run() -> void:
	_prepare_dirs()
	if not await _step_start():
		return
	await _step_pick()
	await _step_buy_p1()
	await _step_tick()
	await _step_settings_menu()
	var saved: GameState = _step_save()
	_step_load(saved)
	await _step_debug_menu()
	_step_telemetry()
	await SmokeMenu.new(self).roundtrip()
	_step_playthrough()
	await _step_satire()
	await _checks().resistance(_main)
	await _step_free_world()
	await SmokeFleet.new(self).run()
	await SmokeGym.new(self).run()
	await SmokeTrader.new(self).run()
	await _step_full_run()
	SmokeAudio.new(self).summary()


# --- Schritte ----------------------------------------------------------------------------


func _step_start() -> bool:
	_app = APP.instantiate() as App
	add_child(_app)
	await get_tree().process_frame
	if not await SmokeMenu.new(self).start_from_title():
		return false
	_main = _app.game
	_world = _main.get_node("World") as GameWorld
	if not _check(GameManager.is_running(), "Partie läuft nach dem Start"):
		return false
	_check(GameManager.persist and GameManager.player_game, "Spielstand-Partie (Smoke-Pfad)")
	for i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	var trees: int = _world.renderer.tree_count()
	_check(trees > 20000, "Wald aufgebaut")
	_check(
		absf(_world.rig.current_eye_height() - ViewEnvelope.EYE_HEIGHT) < 1e-3, "zu Fuß, Augenhöhe"
	)
	_check(_main.call("wants_captured_mouse") as bool, "Maus gefangen (Umsehen ohne Taste)")
	_check(AudioManager.is_attached(), "Ton: Hauptszene beim AudioManager angemeldet")
	# Mit der Blender-Karte liegt der Hauptfluss 55 m neben dem Lager (im 150-m-Umkreis Wasser).
	var forest_min: float = 0.5 if _world.renderer.terrain.map != null else 0.9
	_check(AudioManager.ambience_target().x > forest_min, "Ton: voller Regenwald zu Beginn")
	_check(AudioManager.music_track() != "", "Ton: Musik läuft")
	var hud: Hud = _main.find_child("Hud", true, false) as Hud
	_check(
		hud.hint_key() == tr("HINT_CAP_INTRO_WALK"),
		"Einführung: erster Hinweis „Laufen“ (%s)" % hud.hint_key()
	)
	_ok(
		(
			"Spiel startet: %d Bäume in %d Chunks um die Kamera, %d Frames"
			% [trees, _world.renderer.streamer.loaded_chunks(), WARMUP_FRAMES]
		)
	)
	return true


func _step_pick() -> void:
	# Hingehen: vor den nächsten Baum treten, Stamm ins Fadenkreuz (Reichweite 3 m).
	var near: ForestCells.TreeInfo = _nearest_standing()
	if not _check(near != null, "Baum in der Nähe"):
		return
	_world.step_to(near, 1.6)
	var target: ForestCells.TreeInfo = _world.target_tree()
	if not _check(target != null, "Baum im Fadenkreuz in Reichweite"):
		return
	var st: GameState = GameManager.session.state
	var capital_before: float = st.capital
	var front_before: float = _world.renderer.felled_trees
	var center: Vector3 = _world.renderer.streamer.local_of(target)
	var standing_before: int = _world.renderer.streamer.standing_near(center, 25.0, 9999).size()
	# Zahnstocher (M5.6b) = 1/255 mittlerer Baum je Schlag; die Baumklasse (M5.5b Teil 3)
	# bestimmt das Gewicht: genau ceil(Gewicht / Anteil) Schläge, vor dem letzten steht er noch.
	var exact: float = 1.0 / GameManager.session.strike_share(target)
	var clicks: int = roundi(exact) if absf(exact - roundf(exact)) < 1e-6 else ceili(exact)
	var counted: int = 0
	for i: int in clicks:
		if i == clicks - 1:
			_check(_world.renderer.streamer.is_standing(target), "vor dem letzten Schlag steht er")
		if _world.use_tool():
			counted += 1
		await get_tree().process_frame
	_check(counted == clicks, "jeder Schlag zählt (%d/%d)" % [counted, clicks])
	_check(not _world.renderer.streamer.is_standing(target), "anvisierter Baum ist gefallen")
	_check(
		absf(_world.renderer.felled_trees - front_before) < 1e-6, "an der Front fiel dafür keiner"
	)
	_check(
		_world.renderer.streamer.standing_near(center, 25.0, 9999).size() == standing_before - 1,
		"gefällt und fehlende Bäume im Umkreis stimmen überein"
	)
	_check(_world.effects.falling_count() >= 1, "Baum kippt sichtbar um (Fall-Animation)")
	_check(_world.rig.is_tool_swinging(), "Werkzeug schwingt beim Schlag")
	# Handholz (M5.7 Teil 2): Fällen zahlt erst beim Händler; Stamm tragen und verkaufen.
	var hud_logs: Hud = _main.find_child("Hud", true, false) as Hud
	await _checks().check_hand_logs(_world, hud_logs, capital_before)
	await get_tree().process_frame
	var hud: Hud = _main.find_child("Hud", true, false) as Hud
	_check(
		hud.hint_key() == "" and not st.progress.tree_unlocked,
		(
			"Einführung: Tab bleibt bis P1 bezahlbar gesperrt, kein Hinweis darauf (%s)"
			% hud.hint_key()
		)
	)
	_check(AudioManager.played_count(AudioCues.AXE_HIT) > 0, "Ton: Axt-Treffer")
	_ok(
		(
			"Baum (%d, %d) in Reichweite gefällt: %d Schläge, Kapital %.2f -> %.2f"
			% [target.gx, target.gz, clicks, capital_before, st.capital]
		)
	)


func _step_buy_p1() -> void:
	var view: SkillTreeView = _main.find_child("SkillTree", true, false) as SkillTreeView
	var st: GameState = GameManager.session.state
	# Weiterklicken, bis P1 bezahlbar ist (M5.6b: 0 $ Startkapital, Zahnstocher und dann die
	# nächsten Werkzeuge; ohne Ziel zählt der Klick wie im Simulator).
	# M5.8: P1 kostet jetzt einige hundert $; der Weg dahin führt wie beim Spieler über die
	# Werkzeug-Leiter des Händlers (Befehl `shop_buy`, sobald das nächste Werkzeug bezahlbar ist).
	var guard: int = 0
	while GameManager.session.shop.producer_row("p1").cost > st.capital and guard < 20000:
		GameManager.submit(GameCommand.click())
		guard += 1
		if guard % 25 == 0:
			_buy_next_tool(st)
	_press_key(KEY_TAB)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(
		view.is_open and not _world.input_enabled, "Tab öffnet die Wachstumsstrategie, Welt ruht"
	)
	_check(not (_main.call("wants_captured_mouse") as bool), "Maus frei im Baum")
	view.refresh()
	var s: SkillTree.Status = view.node_status("p1")
	_check(s != null and s.state == SkillTree.State.AFFORDABLE, "Knoten P1 bezahlbar")
	# Echter Mausklick auf den Knoten (Drücken und Loslassen ohne Ziehen).
	var at: Vector2 = view.node_screen_position("p1") + view.get_global_position()
	for pressed: bool in [true, false]:
		var mb: InputEventMouseButton = InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.position = at
		mb.global_position = at
		get_viewport().push_input(mb, true)
		await get_tree().process_frame
	_check(st.get_bought("p1") == 1, "Klick auf den Knoten kauft P1")
	_check(AudioManager.played_count(AudioCues.BUY) > 0, "Ton: Kasse beim Kauf")
	# Schnellkauf Q: die Empfehlung (genug Kapital geben; M5.8: auch für Werk-Linien wie Schnittholz).
	st.capital += 1.0e6
	view.refresh()
	var rec: String = view.recommended_node()
	var before: int = GameManager.session.tree.invested(GameManager.session.tree.node(rec).path)
	_press_key(KEY_Q)
	await get_tree().process_frame
	var after: int = GameManager.session.tree.invested(GameManager.session.tree.node(rec).path)
	_check(rec != "" and after > before, "Q kauft die Empfehlung (%s)" % rec)
	# Leertaste springt zur Empfehlung, Mausrad zoomt.
	view.zoom_at(view.size * 0.5, 1.5)
	_check(view.zoom > view.fit_zoom(), "Mausrad zoomt")
	_press_key(KEY_TAB)
	await get_tree().process_frame
	_check(not view.is_open and _world.input_enabled, "Tab schließt die Wachstumsstrategie")
	_p1_bought = st.get_bought("p1")
	_ok(
		(
			"P1 über die Wachstumsstrategie gekauft (Bestand %d), Q kaufte %s"
			% [st.get_bought("p1"), rec]
		)
	)


## Kauft das nächste Werkzeug beim Händler, falls es bezahlbar ist (Befehl `shop_buy`).
func _buy_next_tool(st: GameState) -> void:
	for o: ShopCatalog.Offer in ShopCatalog.offers(GameManager.session.defs, st, st.host()):
		if o.cat == DefsProgress.CAT_TOOL and o.affordable:
			ShopAccess.to_counter(GameManager.session.defs, st.host())
			GameManager.submit(GameCommand.shop_buy(o.id))
			return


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
	_check(AudioManager.played_count(AudioCues.TREE_FALL) > 0, "Ton: Baumfall beim Aufprall")
	_ok(
		(
			"tickt: %.1f s Spielzeit, %.3f Bäume produziert, %d ticked-Signale"
			% [st.play_time_s - t0, st.felled - f0, ticks[0]]
		)
	)


## M5: Einstellungsmenü (seit M5.6b über das Esc-Menü), Regler wirken und werden gespeichert,
## Lizenz-Screen, Fahrstuhlmusik solange das Menü offen ist.
func _step_settings_menu() -> void:
	var pause: PauseMenu = _main.find_child("PauseMenu", true, false) as PauseMenu
	if not _check(pause != null, "Esc-Menü vorhanden"):
		return
	var menu: SettingsMenu = pause.settings
	_press_action(PauseMenu.ACTION_TOGGLE)
	await get_tree().process_frame
	_check(pause.is_open(), "Esc öffnet das Esc-Menü")
	_check(not _world.input_enabled, "Welt gesperrt, solange das Menü offen ist")
	pause.button("Save").pressed.emit()
	_check(pause.status_text() != "" and SaveManager.has_save(), "Esc-Menü: Speichern")
	pause.button("Settings").pressed.emit()
	_check(menu.is_open(), "Esc-Menü: Einstellungen öffnen")
	AudioManager.update_mix(AudioManager.snapshot())
	_check(AudioManager.music_track() == "local_forecast", "Fahrstuhlmusik im Menü")
	var old_music: float = AudioManager.volume(AudioMix.VOL_MUSIC)
	menu.set_slider(AudioMix.VOL_MUSIC, 0.3)
	_check(is_equal_approx(AudioManager.volume(AudioMix.VOL_MUSIC), 0.3), "Musik-Regler wirkt")
	menu.show_licenses()
	var ls: LicenseScreen = menu.license_screen
	var filled: int = 0
	for tab: int in LicenseScreen.TAB_KEYS.size():
		ls.select_tab(tab)
		await get_tree().process_frame
		if ls.text_for(tab as LicenseScreen.Tab).length() > 200:
			filled += 1
	_check(filled == LicenseScreen.TAB_KEYS.size(), "Lizenz-Screen: alle Reiter gefüllt")
	_check(ls.text_for(LicenseScreen.Tab.MUSIC).contains("Kevin MacLeod"), "Pflichtnennung Musik")
	_press_action(PauseMenu.ACTION_TOGGLE)
	await get_tree().process_frame
	_check(not ls.visible and menu.is_open(), "Esc schließt die Lizenzen, Menü bleibt")
	# M5.5 Teil 6: Grafik „Niedrig“ wirkt sofort auf die Welt.
	menu.cycle_quality()
	await get_tree().process_frame
	_check(
		(
			menu.quality.level == GraphicsQuality.LOW
			and absf(_world.renderer.streamer.radius - GraphicsQuality.LOW_TREES_RADIUS) < 0.5
			and not _world.renderer.grass().visible
			and not _world.look.sun.shadow_enabled
		),
		"Grafik „Niedrig“: 240 m, kein Gras, keine Schatten"
	)
	_press_action(PauseMenu.ACTION_TOGGLE)
	await get_tree().process_frame
	_check(not menu.is_open() and pause.is_open(), "Esc schließt die Einstellungen")
	_press_action(PauseMenu.ACTION_TOGGLE)
	await get_tree().process_frame
	_check(not pause.is_open() and _world.input_enabled, "Esc schließt das Esc-Menü")
	var cfg: ConfigFile = ConfigFile.new()
	var saved_ok: bool = cfg.load(AudioManager.settings_path) == OK
	var saved_music: float = cfg.get_value("audio", "music", -1.0) as float if saved_ok else -1.0
	_check(is_equal_approx(saved_music, 0.3), "Regler beim Schließen gespeichert")
	_check(
		str(cfg.get_value("graphics", "quality", "")) == GraphicsQuality.LOW,
		"Grafik-Stufe beim Schließen gespeichert"
	)
	_main.call("apply_quality", GraphicsQuality.new())
	GraphicsQuality.new().save_to(AudioManager.settings_path)
	AudioManager.set_volume(AudioMix.VOL_MUSIC, old_music)
	AudioManager.update_mix(AudioManager.snapshot())
	_check(AudioManager.music_track() != "local_forecast", "nach dem Menü zurück zur Playlist")
	_ok("Einstellungsmenü: Esc, Regler gespeichert, Lizenz-Screen mit %d Reitern" % filled)


func _step_save() -> GameState:
	_world.sync()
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
	var pw: PackedFloat64Array = _world.player_world()
	_check(
		absf(pw[0] - saved.host().x) < 0.01 and absf(pw[1] - saved.host().z) < 0.01,
		"Spielerposition geladen"
	)
	_check(st.hand.tree_count() == saved.hand.tree_count(), "von Hand gefällte Bäume geladen")
	_ok(
		(
			"lädt: P1 %d, %d Klicks, %.3f gefällt, Spieler bei (%.1f, %.1f)"
			% [st.get_bought("p1"), st.clicks, st.felled, pw[0], pw[1]]
		)
	)


func _step_debug_menu() -> void:
	var menu: DebugMenu = _main.find_child("DebugMenu", true, false) as DebugMenu
	if not _check(menu != null, "Debug-Menü vorhanden (Debug-Build)"):
		return
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_F4
	ev.keycode = KEY_F4
	ev.pressed = true
	get_viewport().push_input(ev)
	await get_tree().process_frame
	_check(menu.is_open(), "F4 öffnet das Debug-Menü")
	var st: GameState = GameManager.session.state
	var cap: float = st.capital
	menu.press("money")
	_check(is_equal_approx(st.capital, maxf(cap, DebugTools.MIN_CAPITAL_BASE) * 10.0), "Geld ×10")
	var t0: float = st.play_time_s
	menu.press("skip_600")
	_check(absf(st.play_time_s - t0 - 600.0) < 1e-6, "10 min vorgespult")
	menu.press("next_stage")
	await get_tree().process_frame
	var th: PackedFloat64Array = GameManager.defs.zoom_thresholds()
	_check(st.felled >= th[0] - 1e-6, "Maßstabsstufe 2 erreicht")
	_check(_world.effects.falling_count() == 0, "Debug-Sprung ohne Fall-Animation")
	menu.press("load_p3")
	await get_tree().process_frame
	var cp: GameState = GameManager.session.state
	_check(cp.get_bought("p3") >= 1 and cp.get_bought("p4") == 0, "Checkpoint P3 geladen")
	_check(not GameManager.persist, "Checkpoint-Partie speichert nicht")
	menu.press("back_to_save")
	var back: GameState = GameManager.session.state
	_check(
		back.get_bought("p3") == 0 and back.get_bought("p1") == _p1_bought, "Spielstand unberührt"
	)
	menu.set_open(false)
	_ok(
		(
			"Debug-Menü: Geld ×10, +10 min, Maßstabsstufe, Checkpoint P3 (%s), zurück"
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


## Freie Welt (M5.5 Teil 1): Laufen und Springen über die echten Input-Aktionen, Schlag ins
## Leere ohne Ertrag, Debug-Teleport an die Rodungsfront und dort fällen, Freiflug in die
## Höhe, Rand der Konzession (gleitender Ursprung) und zurück zum Basislager.
func _step_free_world() -> void:
	GameManager.start_new(false)
	await get_tree().process_frame
	var rig: PlayerRig = _world.rig
	var p0: Vector3 = rig.motion.pos
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for _i: int in 30:
		await get_tree().process_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var walked: float = Vector2(rig.motion.pos.x - p0.x, rig.motion.pos.z - p0.z).length()
	_check(walked > 0.5, "WASD + Umschalt: gelaufen (%.1f m)" % walked)
	Input.action_press("jump")
	var top: float = 0.0
	for _i: int in 40:
		await get_tree().process_frame
		top = maxf(top, rig.motion.pos.y)
		if top > 0.0:
			Input.action_release("jump")
	Input.action_release("jump")
	_check(top > 0.5 and top <= PlayerMotion.JUMP_HEIGHT + 0.03, "Leertaste: Sprung (%.2f m)" % top)
	# Schlag ins Leere: kein Ertrag.
	rig.set_look(0.0, deg_to_rad(80.0))
	var st: GameState = GameManager.session.state
	var cap: float = st.capital
	_check(not _world.use_tool() and st.capital == cap, "Schlag ohne Baum bringt 0 $")
	var hud: Hud = _main.find_child("Hud", true, false) as Hud
	_check(hud.hint_key() == "HINT_NO_TARGET", "Hinweis „Kein Bestand in Reichweite.“")
	# Später im Spiel an die Front teleportieren und dort einen Baum fällen (mit der Axt wie
	# zu dieser Zeit im Spiel, Werkzeug-Leiter M5.6b).
	st.felled = 2.0e5
	st.tool_level = 8
	_world.sync(true)
	_world.debug_action("teleport_front")
	var fp: PackedFloat64Array = _world.player_world()
	var dist: float = Vector2(fp[0], fp[1]).length()
	_check(dist > _world.renderer.clear_radius * 0.4, "Teleport an die Front (%.0f m)" % dist)
	var near: ForestCells.TreeInfo = _nearest_standing()
	var fell_ok: bool = false
	if _check(near != null, "an der Front steht Wald"):
		_world.step_to(near, 1.6)
		var tgt: ForestCells.TreeInfo = _world.target_tree()
		if _check(tgt != null, "Baum an der Front in Reichweite"):
			for _i: int in 60:
				_world.use_tool()
				if not _world.renderer.streamer.is_standing(tgt):
					break
			fell_ok = not _world.renderer.streamer.is_standing(tgt)
	_check(fell_ok, "Baum an der Front von Hand gefällt")
	# Freiflug in die Höhe: Sicht folgt der Höhe, keine Einzelbäume mehr.
	_world.debug_action("free_flight")
	rig.set_height(1500.0)
	await get_tree().process_frame
	_check(rig.camera().far > 1.0e5, "Freiflug 1,5 km: Fernebene folgt der Höhe")
	_check(_world.renderer.streamer.radius == 0.0, "aus der Höhe nur Kacheln und Boden")
	_world.debug_action("free_flight")
	# Rand des Konzessionsgebiets (kompakte Welt): lokale Lage bleibt klein (kein Zittern).
	_world.debug_action("teleport_far")
	await get_tree().process_frame
	var far: PackedFloat64Array = _world.player_world()
	var local_len: float = Vector2(rig.motion.pos.x, rig.motion.pos.z).length()
	_check(Vector2(far[0], far[1]).length() > 800.0, "am Rand der Konzession")
	_check(local_len < WorldOrigin.CELL, "gleitender Ursprung: lokal %.0f m" % local_len)
	await _checks().check_terrain(_world)
	await _checks().check_jungle(_world)
	await _checks().check_buildings(_world)
	await _checks().check_sky(_world)
	_world.debug_action("teleport_base")
	await get_tree().process_frame
	var base: PackedFloat64Array = _world.player_world()
	_check(Vector2(base[0], base[1]).length() < 1.0, "zurück am Basislager")
	_ok(
		(
			"freie Welt: %.1f m gelaufen, Sprung %.2f m, Front bei %.0f m, Freiflug, Konzessionsrand, Basis"
			% [walked, top, dist]
		)
	)


## Simuliert einen echten Tastendruck (gedrückt und wieder losgelassen).
func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.physical_keycode = key
		ev.keycode = key
		ev.pressed = pressed
		get_viewport().push_input(ev)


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
	# Eigene Partie ohne Speichern; die Welt folgt dem Fortschritt.
	GameManager.start_new(false)
	var bot: PlaythroughBot = PlaythroughBot.new(GameManager.session)
	bot.max_time_s = P4_MAX_S
	bot.step_s = 5.0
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
	# M5.5 Teil 4: Die Belegschaft folgt dem Produzentenbestand (zu Fuß keine Statisten mehr).
	_check(_world.crews.member_count() > 0, "Belegschaft an der Front da")
	_check(_world.extras.visible_count() == 0, "zu Fuß keine überhöhten Statisten")
	_ok(
		(
			(
				"Durchlauf bis P4 (echte Spiellogik): %s; %d Käufe, längste Kaufpause %s, "
				+ "%d Prüfer, %d Widerstände, Fortschritt %.5f %%, %d Chunks, %d Crew-Mitglieder, "
				+ "%.1f s Rechenzeit"
			)
			% [
				", ".join(parts),
				bot.purchases,
				_mmss(bot.longest_gap_s),
				bot.inspector_bribes,
				bot.resistances_paid,
				GameManager.session.eco.progress(st) * 100.0,
				_world.renderer.streamer.loaded_chunks(),
				_world.crews.member_count(),
				(Time.get_ticks_msec() - t_start) / 1000.0
			]
		)
	)


## Wahrzeichen, Erfolgs-Toast, Ticker und Quartalsbericht in der laufenden Hauptszene.
func _step_satire() -> void:
	var played: GameState = GameManager.session.state
	_check(played.landmark_times.size() >= 6, "Durchlauf: Wahrzeichen-Erfolge eingetragen")
	_check(played.report_quarter >= 2, "Durchlauf: Quartale abgeschlossen")
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	# M5.6b: Ein neues Spiel meldet zuerst das Startwerkzeug; danach die Warteschlange leeren,
	# damit die Wahrzeichen-Meldung unten vorne steht.
	var tk: NewsTicker = GameManager.session.ticker
	var first_tool: String = GameManager.defs.tools[0].ticker_key
	_check(tk.pending() > 0 and tk.next_key(0) == first_tool, "Ticker: Spruch zum Zahnstocher")
	while tk.pending() > 0:
		tk.next_key(0)
	var toast: AchievementToast = (
		_main.find_child("AchievementToast", true, false) as AchievementToast
	)
	var bar: TickerBubble = _main.find_child("NewsTicker", true, false) as TickerBubble
	var dialog: QuarterlyDialog = (
		_main.find_child("QuarterlyDialog", true, false) as QuarterlyDialog
	)
	var reached: Array[String] = []
	var on_landmark: Callable = func(lm: Defs.LandmarkDef) -> void: reached.append(lm.id)
	GameManager.landmark_reached.connect(on_landmark)
	st.bought["p1"] = 10
	st.felled = 45000.0
	st.play_time_s = 899.0
	var waited: int = 0
	while not (_main.call("has_ready_report") as bool) and not dialog.visible and waited < 600:
		await get_tree().process_frame
		waited += 1
	GameManager.landmark_reached.disconnect(on_landmark)
	_check(reached.size() == 3, "drei Wahrzeichen gemeldet (%s)" % ", ".join(reached))
	_check(toast.is_showing() and toast.current_id() == "football", "Erfolgs-Toast sichtbar")
	_check(
		(_main.call("has_ready_report") as bool) or dialog.visible,
		"Quartalsbericht liegt nach 15 min Spielzeit vor (Toast statt Unterbrechung)"
	)
	if not dialog.visible:
		_press_key(KEY_J)
		await get_tree().process_frame
	_check(dialog.visible, "Taste J öffnet den Quartalsbericht")
	_check(not _world.input_enabled, "Bericht blockiert Klicks in die Welt")
	bar.clear()
	bar.advance(0.0)
	_check(
		(
			bar.visible_keys().size() > 0
			and bar.visible_keys()[0].begins_with("LM_")
			and bar.visible_keys()[0].ends_with("_TICKER")
		),
		"Ticker zeigt die Wahrzeichen-Meldung zuerst (%s)" % ", ".join(bar.visible_keys())
	)
	var ok: Button = dialog.find_child("OkButton", true, false) as Button
	if ok != null:
		ok.pressed.emit()
	_check(not dialog.visible and _world.input_enabled, "OK schließt den Bericht")
	var lost: int = GameManager.session.stats().species_lost
	_check(lost > 0, "Baumarten-Zähler läuft")
	_ok(
		(
			(
				"Satire: %d Wahrzeichen (%s), Toast, Ticker „%s“, Quartalsbericht nach %d Frames, "
				+ "%d Baumarten eingestellt"
			)
			% [reached.size(), ", ".join(reached), bar.item_text(0), waited, lost]
		)
	)


## Gieriger Bot für den kompletten Durchlauf auf der aktuellen Partie der Hauptszene.
func _full_run_bot(on_step: Callable) -> PlaythroughBot:
	var bot: PlaythroughBot = PlaythroughBot.new(GameManager.session)
	bot.strategy = PlaythroughBot.Strategy.GREEDY
	bot.max_time_s = FULL_RUN_MAX_S
	# Der Bot spielt die Partie der Hauptszene: Ereignisse gehen wie im Spiel an die Signale.
	bot.event_sink = GameManager.dispatch_events
	bot.on_step = on_step
	return bot


## Kompletter Durchlauf (M4-Abnahme): vom ersten Baum bis zum Spielende.
func _step_full_run() -> void:
	GameManager.start_new(false)
	var steps: Array[int] = [0]
	# M5.5 Teil 6: Fahrzeugwechsel im Durchlauf – jedes neu gekaufte Fahrzeug wird sofort
	# bestiegen (Bodenfahrzeuge am Boden, Flieger auf Gipfelhöhe), das vorige verlassen.
	var boarded: PackedStringArray = []
	var board_fails: PackedStringArray = []
	var on_step: Callable = func() -> void:
		steps[0] += 1
		if steps[0] % 60 == 0:
			_world.sync()
		for id: String in GameManager.session.state.fleet_owned:
			if not boarded.has(id):
				boarded.append(id)
				if not _switch_vehicle(id):
					board_fails.append(id)
	var bot: PlaythroughBot = _full_run_bot(on_step)
	var t_start: int = Time.get_ticks_msec()
	bot.play_until_bought("p4")
	var p4_s: float = bot.unlock_times.get("p4", -1.0) as float
	# Der gierige Bot ohne Gym und Handarbeit braucht für die neue Leiter bis P10 über 40 h:
	# ab P4 setzt der Durchlauf auf dem Checkpoint P5 (Simulator-Profil „aktiv“) fort.
	GameManager.load_checkpoint("res://data/checkpoints/p5.json")
	bot = _full_run_bot(on_step)
	bot.step_s = 5.0
	var reached: bool = bot.play_until_bought("p10")
	var st: GameState = GameManager.session.state
	_world.sync()
	_check(
		boarded.size() == GameManager.defs.vehicles.size() and board_fails.is_empty(),
		(
			"Fahrzeugwechsel im Durchlauf: %d/%d bestiegen, Fehler: %s"
			% [boarded.size(), GameManager.defs.vehicles.size(), ",".join(board_fails)]
		)
	)
	if _world.rig.in_vehicle():
		_world.fleet.leave_vehicle()
	_world.rig.set_flying(false)
	_world.teleport(0.0, 0.0, 0.0)
	if not _check(reached, "P10 im kompletten Durchlauf erreicht"):
		return
	var p10_s: float = st.play_time_s
	var p10_progress: float = GameManager.session.eco.progress(st)
	_ok(
		(
			(
				"Durchlauf bis P10 (echte Spiellogik, gierig): P4 nach %s, P10 nach %s bei %.2f %% "
				+ "Fortschritt; %d Käufe, %d Prüfer, %d Widerstände, %d Wahrzeichen, %.1f s Rechenzeit"
				+ "; Fahrzeugwechsel %d/%d (%s)"
			)
			% [
				_mmss(p4_s),
				_mmss(p10_s),
				p10_progress * 100.0,
				bot.purchases,
				bot.inspector_bribes,
				bot.resistances_paid,
				st.landmark_times.size(),
				(Time.get_ticks_msec() - t_start) / 1000.0,
				boarded.size(),
				GameManager.defs.vehicles.size(),
				",".join(boarded)
			]
		)
	)
	await _finale_live(p10_s)
	if not GameManager.session.is_finished():
		# Der Urwald ist erschöpft, die Plantage liefert den Rest (FORTSCHRITT 7.5): hier abgekürzt.
		GameManager.session.state.felled = GameManager.defs.target_trees
		GameManager.flush_events()
		await get_tree().process_frame
	if GameManager.session.is_finished():
		await _end_sequence()


## Steigt in [param id] um (vorher aussteigen); prüft Fahrzeug und Augenhöhe.
func _switch_vehicle(id: String) -> bool:
	if _world.rig.in_vehicle():
		_world.fleet.leave_vehicle()
	_world.rig.set_flying(false)
	var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(id)
	var eye: float = ViewEnvelope.EYE_HEIGHT if v.is_ground() else v.ceiling
	if not _world.fleet.board_at_pose(id, eye):
		return false
	var h: float = _world.rig.current_eye_height()
	var ok: bool = _world.rig.in_vehicle() and _world.rig.vehicle.def.id == id
	return ok and (v.is_ground() or absf(h - eye) < maxf(eye * 0.05, 5.0))


## Kettenzug-Finale live in der Hauptszene (Zeitraffer): Übertakten per Button und Linksklick,
## eine absichtliche Kettenriss, dann bis zum letzten Baum.
func _finale_live(p10_s: float) -> void:
	var st: GameState = GameManager.session.state
	var panel: EventPanel = _main.find_child("EventPanel", true, false) as EventPanel
	var vignette: FinaleVignette = _main.find_child("FinaleVignette", true, false) as FinaleVignette
	var card: FinaleCard = panel.finale_card()
	var finished: Array[int] = [0]
	var shutdowns: Array[int] = [0]
	var on_finished: Callable = func() -> void: finished[0] += 1
	var on_shutdown: Callable = func() -> void: shutdowns[0] += 1
	GameManager.game_finished.connect(on_finished)
	GameManager.finale_shutdown.connect(on_shutdown)
	await get_tree().process_frame
	panel.refresh()
	_check(panel.is_finale_shown(), "Karte „Kettenzug-Steuerung“ im Finale sichtbar")
	_check(vignette.visible, "Bildrand des Finales sichtbar")
	var heat0: float = st.pull_tension
	card.overclock_button().pressed.emit()
	_check(st.pull_tension > heat0, "Button „Übertakten“ heizt die Replikation an")
	var heat1: float = st.pull_tension
	var clicked: bool = false
	_world.rig.set_look(0.0, deg_to_rad(80.0))
	for _i: int in 5:
		clicked = _world.use_tool() or clicked
	_check(clicked and st.pull_tension > heat1, "Linksklick spannt auch ohne Ziel (Ketten überall)")
	# Absichtlich überhitzen: Kettenriss mit Anzeige und gesperrtem Button.
	var guard: int = 0
	while shutdowns[0] == 0 and guard < 100:
		card.overclock_button().pressed.emit()
		guard += 1
	await get_tree().process_frame
	panel.refresh()
	_check(shutdowns[0] == 1 and st.pull_snap_s > 0.0, "Kettenriss bei 100 % Wärmelast")
	_check(card.overclock_button().disabled, "Übertakten während der Kettenriss gesperrt")
	_check(card.text().contains(tr("FINALE_SHUTDOWN_TITLE")), "Karte zeigt die Wartungspause")
	# Bis zum Ende im Zeitraffer, dabei die Wärmelast hoch halten.
	GameManager.set_time_scale(FINALE_TIME_SCALE)
	# Deterministisch: GameManager angehalten, die Sitzung wird je Bild mit festem Schritt
	# vorangetrieben (statt mit der Wanduhr). Sonst hängt die Wärmelast-Kühlung je Bild von der
	# Last des Rechners ab und das Finale schwankte zwischen 14:13 und 15:13.
	GameManager.frozen = true
	var steps: int = 0
	var max_band: int = 0
	# Das Finale endet, wenn der Wald leer oder der Urwald erschöpft ist (Plantagen-Kreislauf).
	while GameManager.session.finale().active and steps < FINALE_MAX_STEPS:
		steps += 1
		GameManager.dispatch_events(
			GameManager.session.advance(FINALE_STEP_S, FINALE_TIME_SCALE, 0.0).events
		)
		GameManager.ticked.emit()
		var f: GameSession.FinaleStatus = GameManager.session.finale()
		max_band = maxi(max_band, f.band)
		# Bis knapp unter die Kettenriss heizen; mehrere Klicks je Bild, weil im Zeitraffer
		# je Bild viel Wärme abkühlt (bei langsamen Bildern sonst nie im obersten Band).
		var presses: int = 0
		while f.active and not f.is_shut_down() and f.heat < 0.85 and presses < 20:
			card.overclock_button().pressed.emit()
			presses += 1
			f = GameManager.session.finale()
			max_band = maxi(max_band, f.band)
		await get_tree().process_frame
	await get_tree().process_frame
	GameManager.frozen = false
	GameManager.set_time_scale(1.0)
	GameManager.game_finished.disconnect(on_finished)
	GameManager.finale_shutdown.disconnect(on_shutdown)
	var finale_s: float = st.play_time_s - p10_s
	var done: bool = GameManager.session.is_finished()
	_check(done or GameManager.session.sim.urwald_exhausted(st), "Urwald nach dem Finale erschöpft")
	_check(
		finished[0] == (1 if done else 0), "Spielende höchstens einmal gemeldet (%d)" % finished[0]
	)
	# 15 min: Mit dem geeichten Werk F3 kommt P10 früher (≈ 5 % Fortschritt), es bleibt mehr Urwald.
	_check(finale_s <= 900.0, "Finale höchstens 15 min (%s)" % _mmss(finale_s))
	_check(max_band == GameManager.defs.finale.bands.size() - 1, "oberstes Band erreicht")
	panel.refresh()
	_check(not panel.is_finale_shown(), "Finale-Karte nach dem Ende weg")
	_check(not GameManager.submit(GameCommand.click()).ok, "nach dem Finale fällt kein Klick mehr")
	_ok(
		(
			(
				"Kettenzug-Finale live im Zeitraffer ×%d: %s Spielzeit, %d Kettenriss(en), "
				+ "oberstes Band %d, %.1f s simulierte Echtzeit"
			)
			% [
				roundi(FINALE_TIME_SCALE),
				_mmss(finale_s),
				st.pull_snaps,
				max_band,
				float(steps) * FINALE_STEP_S
			]
		)
	)


## Endsequenz und Abschlussbericht, „Ebene betrachten“, „Neue Partie“.
func _end_sequence() -> void:
	var screen: EndScreen = _main.find_child("EndScreen", true, false) as EndScreen
	var hud: Hud = _main.find_child("Hud", true, false) as Hud
	_check(screen.visible and screen.phase() == EndScreen.Phase.FADING, "Endsequenz beginnt")
	_check(not _world.input_enabled, "Welt nimmt in der Endsequenz keine Klicks an")
	AudioManager.update_mix(AudioManager.snapshot())
	_check(AudioManager.is_silencing(), "Ton: Endsequenz still (Musik und Ambiente aus)")
	var t0: int = Time.get_ticks_msec()
	var saw_silence: bool = false
	while not screen.is_report_shown() and Time.get_ticks_msec() - t0 < 15000:
		saw_silence = saw_silence or screen.is_silence_shown()
		await get_tree().process_frame
	var secs: float = (Time.get_ticks_msec() - t0) / 1000.0
	_check(saw_silence, "Stille mit „Restbestand: 0 Bäume“")
	_check(hud.modulate.a < 0.01, "HUD in der Endsequenz ausgeblendet")
	_check(screen.is_report_shown(), "Abschlussbericht erscheint von selbst")
	_check(secs >= EndScreen.REPORT_AT_S - 1.0, "Stille dauert einige Sekunden (%.1f s)" % secs)
	var r: EndReport = screen.shown_report()
	if not _check(r != null, "Endstatistik vorhanden"):
		return
	_check(r.finished and r.felled == r.target, "Endstatistik: alles gefällt")
	_check(r.species_lost == r.species_total, "Endstatistik: alle Baumarten eingestellt")
	_check(r.achievements_unlocked() == r.achievements_total, "Endstatistik: alle Erfolge")
	_check(r.finale_s > 0.0 and r.pull_snaps >= 1, "Endstatistik: Finale mit Kettenriss")
	var fmt: NumberFormat = GameManager.number_format
	var text: String = screen.text()
	_check(text.contains(fmt.duration(r.play_time_s)), "Bericht nennt die Spielzeit")
	_check(text.contains(fmt.number(r.co2_t)), "Bericht nennt das CO₂")
	screen.view_button().pressed.emit()
	_check(screen.phase() == EndScreen.Phase.VIEWING and _world.input_enabled, "Ebene betrachten")
	screen.reopen_button().pressed.emit()
	_check(screen.is_report_shown() and not _world.input_enabled, "Bericht zurückgeholt")
	screen.new_game_button().pressed.emit()
	_check(GameManager.session.is_finished(), "Neue Partie erst nach Rückfrage")
	screen.new_game_button().pressed.emit()
	await get_tree().process_frame
	_check(not GameManager.session.is_finished(), "Neue Partie beginnt")
	_check(not screen.visible and hud.modulate.a > 0.99, "HUD nach „Neue Partie“ wieder da")
	# Unter Parallel-Last (verify-Standardlauf) gibt die Welt die Eingabe ggf. erst ein
	# paar Bilder später frei; höchstens 30 Bilder warten.
	for _i: int in 30:
		if _world.input_enabled:
			break
		await get_tree().process_frame
	_check(
		_world.input_enabled,
		(
			"Welt nimmt wieder Klicks an (offline %s, quartal %s, ende %s, pause %s, baum %s)"
			% [
				(_main.get("offline_dialog") as CanvasItem).visible,
				(_main.get("quarterly_dialog") as CanvasItem).visible,
				(_main.get("end_screen") as CanvasItem).visible,
				(_main.get("pause_menu") as CanvasItem).visible,
				(_main.get("tree_view") as Object).get("is_open"),
			]
		)
	)
	_ok(
		(
			(
				"Endsequenz: Stille, Abschlussbericht nach %.1f s (Spielzeit %s, %s Baumarten, "
				+ "%d/%d Erfolge, CO₂ %s t), Ebene betrachten, Neue Partie"
			)
			% [
				secs,
				fmt.duration(r.play_time_s),
				fmt.integer(r.species_lost),
				r.achievements_unlocked(),
				r.achievements_total,
				fmt.number(r.co2_t)
			]
		)
	)


# --- Hilfen ------------------------------------------------------------------------------


## Eigene Spielstand-Plätze und Einstellungsdatei unter user://smoke (nie die des Spielers).
func _prepare_dirs() -> void:
	_remove_tree(SMOKE_DIR)
	DirAccess.make_dir_recursive_absolute(SMOKE_DIR)
	GameManager.stop()
	SaveManager.slots = SaveSlots.new(SMOKE_DIR)
	SaveManager.use_slot(1)
	GameManager.telemetry_dir = SMOKE_DIR.path_join("telemetry")
	GameManager.telemetry_enabled = true
	GameManager.settings_path = SMOKE_DIR.path_join("settings.cfg")
	AudioManager.settings_path = SMOKE_DIR.path_join("settings.cfg")


func _cleanup() -> void:
	if _app != null:
		_app.queue_free()
	GameManager.stop()
	SaveManager.slots = SaveSlots.new("user://")
	SaveManager.use_path(SaveManager.DEFAULT_PATH)
	SaveManager.active_slot = 1
	GameManager.telemetry_dir = TelemetryLog.DEFAULT_DIR
	GameManager.settings_path = GameManager.SETTINGS_PATH
	AudioManager.settings_path = GameManager.SETTINGS_PATH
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


## Nächster stehender Baum zu den Füßen (oder null).
func _nearest_standing() -> ForestCells.TreeInfo:
	var list: Array[ForestCells.TreeInfo] = _world.renderer.streamer.standing_near(
		_world.rig.motion.pos, 40.0, 1
	)
	return list[0] if not list.is_empty() else null


func _mmss(seconds: float) -> String:
	var s: int = roundi(seconds)
	return "%d:%02d" % [floori(s / 60.0), s % 60]


## Ausgelagerte Prüfungen (Gelände, Widerstände), damit die Datei unter der gdlint-Grenze bleibt.
func _checks() -> SmokeWorldChecks:
	return SmokeWorldChecks.new(self, _check, _ok)


func _check(cond: bool, what: String) -> bool:
	if not cond:
		_fails += 1
		print("SMOKE FEHLER: %s" % what)
	return cond


func _ok(text: String) -> void:
	print("SMOKE: %s" % text)

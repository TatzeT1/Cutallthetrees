extends GutTest
## Autoload GameManager (dünne Hülle) und HUD-Szene: Start aus Spielstand bzw. neu,
## Speichern nur mit Erlaubnis, Klick-Signal, Spielende-Signal, Sicherung beim Schließen.
## Benutzt einen eigenen Spielstand-Pfad; der echte Spielstand wird nie berührt.

const TEST_PATH: String = "user://test_game_manager_save.json"
const TEST_TELEMETRY_DIR: String = "user://test_game_manager_telemetry"
const TEST_SETTINGS: String = "user://test_game_manager_settings.cfg"


func before_each() -> void:
	GameManager.stop()
	SaveManager.use_path(TEST_PATH)
	SaveManager.delete_save()
	GameManager.telemetry_dir = TEST_TELEMETRY_DIR
	GameManager.settings_path = TEST_SETTINGS
	GameManager.telemetry_enabled = true
	_clear_telemetry()


func after_each() -> void:
	GameManager.stop()
	SaveManager.delete_save()
	SaveManager.use_path(SaveManager.DEFAULT_PATH)
	_clear_telemetry()
	DirAccess.remove_absolute(TEST_SETTINGS)
	GameManager.telemetry_dir = TelemetryLog.DEFAULT_DIR
	GameManager.settings_path = GameManager.SETTINGS_PATH
	GameManager.telemetry_enabled = true
	SaveManager.slots = SaveSlots.new("user://")
	SaveManager.active_slot = 1


func _clear_telemetry() -> void:
	if not DirAccess.dir_exists_absolute(TEST_TELEMETRY_DIR):
		return
	for f: String in DirAccess.get_files_at(TEST_TELEMETRY_DIR):
		DirAccess.remove_absolute(TEST_TELEMETRY_DIR.path_join(f))
	DirAccess.remove_absolute(TEST_TELEMETRY_DIR)


func _telemetry_text() -> String:
	var path: String = GameManager.telemetry_path()
	return FileAccess.get_file_as_string(path) if path != "" else ""


func test_not_started_by_default() -> void:
	assert_false(GameManager.is_running(), "startet nie von selbst (Tests, Werkzeuge)")
	assert_eq(GameManager.submit(GameCommand.click()).number("trees"), 0.0)
	assert_eq(GameManager.save_now(), ERR_UNAVAILABLE)


func test_start_new_without_persist_never_saves() -> void:
	assert_true(GameManager.start_new(false))
	assert_true(GameManager.is_running())
	assert_eq(GameManager.save_now(), ERR_UNAVAILABLE)
	GameManager.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_false(SaveManager.has_save(), "kein Spielstand geschrieben")


func test_start_from_save_writes_and_reloads() -> void:
	watch_signals(GameManager)
	assert_true(GameManager.ensure_started())
	assert_signal_emitted(GameManager, "session_started")
	assert_true(SaveManager.has_save(), "neues Spiel wird sofort gesichert")
	assert_false(GameManager.session.resumed)
	GameManager.session.state.bought["p1"] = 3
	GameManager.session.state.felled = 42.0
	assert_eq(GameManager.save_now(), OK)
	GameManager.stop()
	assert_true(GameManager.start_from_save())
	assert_true(GameManager.session.resumed, "Spielstand übernommen")
	assert_eq(GameManager.session.state.get_bought("p1"), 3)
	assert_gte(GameManager.session.state.felled, 42.0)


func test_close_request_saves() -> void:
	GameManager.start_from_save()
	GameManager.session.state.felled = 77.0
	GameManager.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var r: SaveStore.LoadResult = SaveManager.load_game(GameManager.defs)
	assert_true(r.ok())
	assert_eq(r.state.felled, 77.0, "beim Schließen gesichert")


func test_click_emits_signal() -> void:
	GameManager.start_new(false)
	watch_signals(GameManager)
	var trees: float = GameManager.submit(GameCommand.click()).number("trees")
	assert_gt(trees, 0.0)
	assert_signal_emitted_with_parameters(GameManager, "clicked", [trees])
	assert_eq(GameManager.session.state.clicks, 1)


func test_last_click_emits_game_finished_once() -> void:
	# Urwald = Ziel: der letzte Klick fällt den Rest (mit Mehrziel endet das Spiel über die Plantage).
	var goal_mult: float = GameManager.defs.world.goal_mult
	GameManager.defs.world.goal_mult = 1.0
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.felled = GameManager.defs.target_trees - 0.001
	watch_signals(GameManager)
	GameManager.submit(GameCommand.click()).number("trees")
	assert_signal_emit_count(GameManager, "game_finished", 1)
	GameManager.submit(GameCommand.click()).number("trees")
	assert_signal_emit_count(GameManager, "game_finished", 1, "nur einmal")
	GameManager.defs.world.goal_mult = goal_mult


func test_start_with_state_skips_offline() -> void:
	var st: GameState = GameState.new_game(Defs.load_file())
	st.felled = 1e6
	st.last_saved_unix = 1.0  # sehr alt: würde offline sonst 2 h nachrechnen
	assert_true(GameManager.start_with_state(st, false))
	assert_eq(GameManager.session.state.felled, 1e6)
	assert_eq(GameManager.session.offline.seconds_counted, 0.0)


func test_process_ticks_with_real_time() -> void:
	GameManager.start_new(false)
	GameManager.session.state.bought["p1"] = 10
	watch_signals(GameManager)
	await wait_seconds(0.35)
	assert_signal_emitted(GameManager, "ticked")
	assert_gt(GameManager.session.state.felled, 0.0, "Produktion läuft über _process")
	assert_gt(GameManager.session.state.play_time_s, 0.15)


func test_hud_shows_values() -> void:
	GameManager.start_new(false)
	GameManager.session.state.felled = 5.0e6
	var hud: Hud = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate() as Hud
	add_child_autofree(hud)
	await wait_process_frames(2)
	hud.refresh()
	var fmt: NumberFormat = GameManager.number_format
	var capital: Label = hud.get_node("%CapitalValue") as Label
	assert_eq(capital.text, fmt.money(GameManager.session.state.capital))
	var bar: StumpBar = hud.get_node("%StumpBar") as StumpBar
	assert_almost_eq(bar.fraction, ProgressTrack.log_fraction(5.0e6, 3.9e11), 1e-6)
	var lm: Label = hud.get_node("%LandmarkLabel") as Label
	assert_string_contains(lm.text, tr("LM_SYLT_NAME"))
	var pct: Label = hud.get_node("%PercentLabel") as Label
	assert_string_contains(pct.text, fmt.percent_remaining(5.0e6, 3.9e11))


func test_bribe_and_pay_emit_event_resolved() -> void:
	assert_false(GameManager.submit(GameCommand.bribe()).ok, "ohne Partie")
	assert_false(GameManager.submit(GameCommand.pay_resistance()).ok, "ohne Partie")
	GameManager.start_new(false)
	watch_signals(GameManager)
	assert_false(GameManager.submit(GameCommand.bribe()).ok, "kein Prüfer sichtbar")
	assert_signal_not_emitted(GameManager, "event_resolved")
	var st: GameState = GameManager.session.state
	st.inspector_visible_s = 5.0
	assert_true(GameManager.submit(GameCommand.bribe()).ok)
	assert_signal_emit_count(GameManager, "event_resolved", 1)
	st.resistance_kind = GameManager.defs.resistance.kinds[0].id
	st.capital = 1e12
	assert_true(GameManager.submit(GameCommand.pay_resistance()).ok)
	assert_signal_emit_count(GameManager, "event_resolved", 2)
	assert_eq(st.resistance_kind, "")


# --- M2 Teil D: Telemetrie, Zeitraffer, Debug-Aktionen, Checkpoints -----------------------


func test_telemetry_only_for_player_game() -> void:
	GameManager.start_new(false)
	assert_eq(GameManager.telemetry_path(), "", "Werkzeug-Partie schreibt keine Telemetrie")
	GameManager.stop()
	assert_true(GameManager.start_from_save())
	var path: String = GameManager.telemetry_path()
	assert_true(path.begins_with(TEST_TELEMETRY_DIR), "Telemetrie im Testordner")
	assert_true(FileAccess.file_exists(path))
	var text: String = _telemetry_text()
	assert_true(text.begins_with(",".join(TelemetryLog.HEADER)), "Kopfzeile")
	assert_string_contains(text, ",session_start,new,")


func test_telemetry_logs_purchases_events_and_samples() -> void:
	GameManager.start_from_save()
	GameManager.session.state.capital = 1e6
	assert_true(GameManager.submit(GameCommand.buy_node("p1", 1)).ok)
	GameManager.session.state.bought["p1"] = 5
	GameManager.session.state.inspector_visible_s = 5.0
	assert_true(GameManager.submit(GameCommand.bribe()).ok)
	GameManager.session.state.resistance_kind = "court_stop"
	assert_true(GameManager.submit(GameCommand.pay_resistance()).ok)
	GameManager.telemetry.advance(TelemetryLog.SAMPLE_INTERVAL_S - 1e-6)
	GameManager._process(0.0)
	var text: String = _telemetry_text()
	assert_string_contains(text, ",purchase,producer:p1,1.0,")
	assert_string_contains(text, ",inspector_bribed,")
	assert_string_contains(text, ",resistance_paid,court_stop,")
	assert_string_contains(text, ",sample,", "Messzeile nach 30 s Echtzeit")


func test_telemetry_toggle_persists_setting() -> void:
	GameManager.start_from_save()
	GameManager.set_telemetry_enabled(false)
	assert_eq(GameManager.telemetry_path(), "")
	assert_false(GameManager.telemetry_enabled)
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TEST_SETTINGS), OK, "Einstellung gespeichert")
	assert_eq(str(cfg.get_value("telemetry", "enabled", true)), "false")
	GameManager.set_telemetry_enabled(true)
	assert_ne(GameManager.telemetry_path(), "", "wieder an")
	assert_string_contains(_telemetry_text(), ",session_start,telemetry_on,")


func test_telemetry_never_for_tool_session_even_when_enabled() -> void:
	GameManager.start_new(false)
	GameManager.set_telemetry_enabled(false)
	GameManager.set_telemetry_enabled(true)
	assert_eq(GameManager.telemetry_path(), "")
	assert_false(FileAccess.file_exists(TEST_SETTINGS), "Werkzeug speichert keine Einstellung")


func test_time_scale_speeds_up_simulation() -> void:
	GameManager.start_new(false)
	GameManager.set_time_scale(100.0)
	assert_eq(GameManager.time_scale, 100.0)
	var r: GameSession.AdvanceResult = GameManager.session.advance(0.5, GameManager.time_scale)
	assert_eq(r.ticks, 500, "0,5 s Echtzeit = 50 s Spielzeit")
	GameManager.set_time_scale(0.0)
	assert_eq(GameManager.time_scale, 1.0, "nie langsamer als Echtzeit")
	GameManager.stop()
	assert_eq(GameManager.time_scale, 1.0)


func test_debug_actions_emit_ticked() -> void:
	GameManager.start_new(false)
	watch_signals(GameManager)
	var st: GameState = GameManager.session.state
	GameManager.submit(GameCommand.debug("money", 10.0))
	assert_eq(st.capital, 100.0, "10 $ × 10")
	assert_signal_emitted(GameManager, "ticked")
	assert_signal_emitted_with_parameters(GameManager, "debug_applied", ["money"])
	st.bought["p1"] = 1
	GameManager.submit(GameCommand.debug("skip", 60.0))
	assert_almost_eq(st.play_time_s, 60.0, 1e-6)
	assert_eq(st.sim_tick, 600, "Vorspulen zählt den Takt mit")
	var r: CommandResult = GameManager.submit(GameCommand.debug("unlock_producer"))
	assert_eq(GameEvent.text(r.data, "id"), "p2")
	assert_eq(st.get_bought("p2"), 1)
	r = GameManager.submit(GameCommand.debug("next_stage"))
	assert_eq(int(GameEvent.number(r.data, "stage")), 1, "Stufe 2 (0-basiert 1)")
	assert_eq(st.felled, GameManager.defs.zoom_thresholds()[0])


func test_load_checkpoint_never_overwrites_player_save() -> void:
	GameManager.start_from_save()
	GameManager.session.state.capital = 77.0
	GameManager.save_now()
	assert_true(GameManager.load_checkpoint(DebugTools.BUILTIN["p3"]))
	assert_false(GameManager.persist, "Checkpoint-Partie speichert nicht")
	assert_true(GameManager.player_game)
	assert_gte(GameManager.session.state.get_bought("p3"), 1)
	assert_eq(GameManager.save_now(), ERR_UNAVAILABLE)
	GameManager.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_string_contains(_telemetry_text(), ",debug,checkpoint:p3.json,")
	assert_true(GameManager.start_from_save())
	assert_almost_eq(GameManager.session.state.capital, 77.0, 1e-6, "Spielstand unberührt")
	assert_false(GameManager.load_checkpoint("res://data/checkpoints/gibt_es_nicht.json"))


func test_checkpoint_keeps_unsaved_progress_and_credits_no_offline() -> void:
	GameManager.start_from_save()
	var st: GameState = GameManager.session.state
	st.capital = 5000.0
	assert_eq(GameManager.session.shop.buy_producer("p1"), 1, "Kauf seit dem Autosave")
	var bought: int = st.get_bought("p1")
	assert_true(GameManager.load_checkpoint(DebugTools.BUILTIN["p3"]))
	# Die Checkpoint-Partie dauert scheinbar 10 min: Der Spielstand wurde vorher gesichert.
	var saved: SaveStore.LoadResult = SaveManager.load_game(GameManager.defs)
	assert_eq(saved.state.get_bought("p1"), bought, "vor dem Checkpoint gespeichert")
	SaveManager.store.save_state(saved.state, SaveManager.now_unix() - 600.0)
	assert_true(GameManager.start_from_save())
	assert_eq(GameManager.session.state.get_bought("p1"), bought, "Kauf ist noch da")
	assert_lt(GameManager.session.offline.seconds_counted, 1.0, "keine Offline-Gutschrift")
	assert_false(GameManager.session.wants_offline_dialog())


func test_session_long_pause_emits_offline_applied() -> void:
	GameManager.start_new(false)
	watch_signals(GameManager)
	GameManager.session.state.bought["p1"] = 1
	# Wanduhr springt um 2 h (Ruhezustand), die Monotonuhr kaum.
	GameManager._last_wall -= 7200.0
	GameManager._process(0.0)
	assert_signal_emitted(GameManager, "offline_applied")
	assert_gt(GameManager.session.offline.felled, 0.0, "Ertrag statt 0")
	assert_true(GameManager.session.wants_offline_dialog())


func test_slow_world_rebuild_after_new_game_is_no_absence() -> void:
	# Ein Empfänger von session_started braucht lange (Neuaufbau der Welt auf langsamem PC).
	var stall: Callable = func(_o: Simulation.OfflineResult) -> void:
		GameManager._last_wall -= 600.0
	GameManager.session_started.connect(stall)
	GameManager.start_new(false)
	GameManager.session_started.disconnect(stall)
	watch_signals(GameManager)
	GameManager._process(0.0)
	assert_signal_not_emitted(GameManager, "offline_applied")
	assert_false(GameManager.session.wants_offline_dialog(), "kein Dialog nach neuer Partie")


func test_save_checkpoint_roundtrip() -> void:
	var path: String = "user://test_gm_checkpoint/slot.json"
	GameManager.start_new(false)
	GameManager.session.state.bought["p1"] = 12
	assert_eq(GameManager.save_checkpoint(path), OK)
	GameManager.session.state.bought["p1"] = 0
	assert_true(GameManager.load_checkpoint(path))
	assert_eq(GameManager.session.state.get_bought("p1"), 12)
	assert_eq(str(DebugTools.checkpoint_meta(path).get("source", "")), "debug_menu")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path.get_base_dir())
	GameManager.stop()
	assert_eq(GameManager.save_checkpoint(path), ERR_UNAVAILABLE)


func test_save_slots_switch_save_and_delete() -> void:
	DirAccess.make_dir_recursive_absolute("user://test_gm_slots")
	SaveManager.slots = SaveSlots.new("user://test_gm_slots")
	for i: int in range(1, SaveSlots.SLOT_COUNT + 1):
		SaveManager.slots.delete(i)
	SaveManager.use_slot(1)
	assert_true(GameManager.start_from_save())
	GameManager.session.state.felled = 777.0
	assert_true(GameManager.switch_slot(2), "Wechsel auf leeren Platz")
	assert_eq(SaveManager.active_slot, 2)
	assert_almost_eq(GameManager.session.state.felled, 0.0, 1e-9, "Platz 2 beginnt neu")
	assert_almost_eq(SaveManager.slots.info(1, GameManager.defs).felled, 777.0, 1e-9)
	GameManager.session.state.felled = 55.0
	assert_eq(GameManager.save_to_slot(3), OK)
	assert_eq(SaveManager.active_slot, 3)
	assert_true(GameManager.switch_slot(1))
	assert_almost_eq(GameManager.session.state.felled, 777.0, 1e-9, "Platz 1 zurück")
	assert_true(GameManager.delete_slot(1), "aktiven Platz löschen = neues Spiel")
	assert_almost_eq(GameManager.session.state.felled, 0.0, 1e-9)
	assert_almost_eq(SaveManager.slots.info(3, GameManager.defs).felled, 55.0, 1e-9)
	assert_false(GameManager.switch_slot(9))
	GameManager.stop()
	for i: int in range(1, SaveSlots.SLOT_COUNT + 1):
		SaveManager.slots.delete(i)


## M5.6b Hauptmenü: Platz neu beginnen (überschreibt), laden, zurück ins Hauptmenü (sichert und
## beendet die Partie, Telemetrie-Ende „menu“), ungültige Plätze.
func test_start_player_slot_and_leave_to_menu() -> void:
	DirAccess.make_dir_recursive_absolute("user://test_gm_menu")
	SaveManager.slots = SaveSlots.new("user://test_gm_menu")
	for i: int in range(1, SaveSlots.SLOT_COUNT + 1):
		SaveManager.slots.delete(i)
	assert_false(GameManager.start_player_slot(0, true), "ungültiger Platz")
	assert_false(GameManager.is_running())
	assert_true(GameManager.start_player_slot(2, true))
	assert_true(GameManager.is_running() and GameManager.persist and GameManager.player_game)
	assert_eq(SaveManager.active_slot, 2)
	assert_true(SaveManager.slots.store(2).has_save(), "neuer Stand sofort abgelegt")
	GameManager.session.state.felled = 4321.0
	var telemetry: String = GameManager.telemetry_path()
	GameManager.leave_to_menu()
	assert_false(GameManager.is_running(), "Partie beendet")
	assert_false(GameManager.persist)
	assert_almost_eq(SaveManager.slots.info(2, GameManager.defs).felled, 4321.0, 1e-9, "gesichert")
	assert_true(
		FileAccess.get_file_as_string(telemetry).contains(",session_stop,menu,"), "Telemetrie-Ende"
	)
	assert_true(GameManager.start_player_slot(2, false), "laden")
	assert_almost_eq(GameManager.session.state.felled, 4321.0, 1e-9)
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TEST_SETTINGS), OK)
	assert_eq(cfg.get_value("save", "slot", 0) as int, 2, "zuletzt genutzter Platz gemerkt")
	# Neues Spiel auf demselben Platz: die laufende Partie wird gesichert, dann überschrieben.
	GameManager.session.state.felled = 5000.0
	assert_true(GameManager.start_player_slot(2, true))
	assert_almost_eq(GameManager.session.state.felled, 0.0, 1e-9, "Platz 2 beginnt neu")
	assert_almost_eq(SaveManager.slots.info(2, GameManager.defs).felled, 0.0, 1e-9)
	assert_false(SaveManager.slots.store(1).has_save(), "andere Plätze unberührt")
	GameManager.stop()
	for i: int in range(1, SaveSlots.SLOT_COUNT + 1):
		SaveManager.slots.delete(i)

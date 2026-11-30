extends Node
## Autoload „GameManager“: dünne Hülle um [GameSession] (Plan 3.2).
##
## - misst die Echtzeit über [method Time.get_ticks_usec] und reicht sie an den Core weiter
##   (10-Hz-Takt, Offline-Rechnung, Spielende-Erkennung liegen in src/core/)
## - lädt beim Start den Spielstand über den SaveManager und rechnet die Abwesenheit nach
## - speichert alle 30 s (Autosave-Uhr im Core), beim Schließen des Fensters und beim Ende
##
## Startet NICHT von selbst: Die Hauptszene ruft [method ensure_started]. So laden
## GUT-Tests, der Balancing-Simulator und Werkzeuge (die das Autoload ebenfalls bekommen)
## nie den Spielstand des Spielers. Werkzeuge rufen [method start_new] mit persist = false.

## Partie gestartet (neu oder geladen). [param offline] = Ergebnis der Offline-Rechnung.
signal session_started(offline: Simulation.OfflineResult)
## Mindestens ein 10-Hz-Schritt wurde simuliert (HUD aktualisieren).
signal ticked
## Ein Werkzeug-Klick hat [param trees] Bäume gefällt.
signal clicked(trees: float)
## Im Shop wurde etwas gekauft (HUD und Shop aktualisieren).
signal purchased
## Ein Ereignis wurde vom Spieler beendet (Umweltprüfer bestochen, Widerstand bezahlt).
signal event_resolved
## Eine lange Pause (Ruhezustand, angehaltener Prozess) wurde während der Partie über die
## Offline-Regel abgerechnet ([param offline] = Ergebnis, Dialog „Während du weg warst“).
signal offline_applied(offline: Simulation.OfflineResult)
## Ein Wahrzeichen wurde erreicht und sein Erfolg freigeschaltet (genau einmal je Partie).
signal landmark_reached(landmark: Defs.LandmarkDef)
## Ein Quartal ist abgeschlossen; [param report] = Kennzahlen und Formulierungen.
signal quarterly_report(report: QuarterlyReport)
## Ein Widerstand hat begonnen bzw. ist vorbei (bezahlt oder abgelaufen); "" = keine Änderung.
signal resistance_changed(started: String, ended: String)
## Das Nanobot-Finale hat begonnen (erster Nanobot, genau einmal je Partie).
signal finale_started
## Die Wärmelast hat die Notabschaltung ausgelöst.
signal finale_shutdown
## Ein Klick hat die Replikation angeheizt (Wärmelast geändert).
signal finale_heated
## Der Wald ist leer (genau einmal pro Partie).
signal game_finished
## Ein Speichervorgang ist abgeschlossen.
signal saved(error: Error)
## Eine Debug-Aktion hat den Spielstand verändert ([param action] = Kurzname).
signal debug_applied(action: String)

## Einstellungen außerhalb des Spielstands (nur Telemetrie an/aus).
const SETTINGS_PATH: String = "user://settings.cfg"

var defs: Defs = null
var session: GameSession = null
## Gemeinsames Zahlenformat für alle UI-Teile (folgt der Sprache des Spiels).
var number_format: NumberFormat = NumberFormat.new()
## false: Es wird nie gespeichert (Werkzeuge, Screenshots, Tests).
var persist: bool = false
## true: Partie des Spielers (aus der Hauptszene gestartet). Nur dann wird Telemetrie
## geschrieben und das Debug-Menü darf Einstellungen speichern.
var player_game: bool = false
## Debug-Zeitraffer (1 = Echtzeit), siehe [method GameSession.advance].
var time_scale: float = 1.0
## true: Die Spielzeit steht (Screenshot-Werkzeug: alle Aufnahmen zeigen denselben Zustand).
var frozen: bool = false
## Telemetrie-CSV schreiben (lokal unter user://telemetry/, keine Netzwerk-Übertragung).
var telemetry_enabled: bool = true
## Laufende Telemetrie-Datei oder null.
var telemetry: TelemetryLog = null
## Telemetrie-Ordner und Einstellungsdatei (Tests ändern sie).
var telemetry_dir: String = TelemetryLog.DEFAULT_DIR
var settings_path: String = SETTINGS_PATH

var _last_usec: int = 0
var _last_wall: float = 0.0
## true, solange eine Checkpoint-/Slot-Partie die Partie des Spielers ersetzt: Beim
## Zurückkehren wird deren Dauer nicht als Offline-Zeit angerechnet.
var _player_suspended: bool = false


func _ready() -> void:
	# Die Zeit läuft auch weiter, wenn der Szenenbaum pausiert (Idle-Spiel).
	process_mode = Node.PROCESS_MODE_ALWAYS
	number_format.set_locale(TranslationServer.get_locale())
	set_process(false)
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var v: Variant = cfg.get_value("telemetry", "enabled", true)
		telemetry_enabled = v is bool and v == true


func _process(_delta: float) -> void:
	if session == null:
		return
	var now: int = Time.get_ticks_usec()
	var real_dt: float = float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	var wall: float = SaveManager.now_unix()
	var wall_gap: float = wall - _last_wall
	_last_wall = wall
	if frozen:
		return
	var r: GameSession.AdvanceResult = session.advance(real_dt, time_scale, wall_gap)
	if r.ticks > 0 or r.offline != null:
		ticked.emit()
	if r.offline != null:
		log_telemetry(TelemetryLog.EV_OFFLINE, "pause", r.offline.seconds_counted)
		offline_applied.emit(r.offline)
	_emit_progress(r.landmarks, r.report)
	_emit_events(r.resistance_started, r.resistance_ended, r.finale_started)
	if r.finished_now:
		_on_finished()
	elif r.autosave_due:
		save_now()
	if telemetry != null and telemetry.advance(real_dt):
		log_telemetry(TelemetryLog.EV_SAMPLE)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED:
			save_now()
			log_telemetry(TelemetryLog.EV_STOP)
		NOTIFICATION_TRANSLATION_CHANGED:
			number_format.set_locale(TranslationServer.get_locale())


## true, wenn eine Partie läuft.
func is_running() -> bool:
	return session != null


## Startet die Partie aus dem Spielstand des Spielers, falls noch keine läuft.
func ensure_started() -> bool:
	if session != null:
		return true
	SaveManager.prepare_player_slots(settings_path)
	return start_from_save()


## Wechselt auf Spielstand-Platz [param slot] (Konzept 0c.6): die laufende Partie wird gesichert,
## dann wird der Platz geladen bzw. dort neu begonnen.
func switch_slot(slot: int) -> bool:
	if not SaveSlots.is_valid(slot):
		return false
	if player_game:
		save_now()
	SaveManager.use_slot(slot)
	SaveManager.remember_slot(settings_path)
	return start_from_save()


## Sichert die laufende Partie zusätzlich auf Platz [param slot] und spielt dort weiter.
func save_to_slot(slot: int) -> Error:
	if session == null or not persist or not SaveSlots.is_valid(slot):
		return ERR_UNAVAILABLE
	SaveManager.use_slot(slot)
	SaveManager.remember_slot(settings_path)
	return save_now()


## Löscht Platz [param slot]. Ist es der aktive, beginnt dort sofort ein neues Spiel.
func delete_slot(slot: int) -> bool:
	if not SaveSlots.is_valid(slot):
		return false
	SaveManager.slots.delete(slot)
	if slot == SaveManager.active_slot and player_game:
		return start_new_player_game()
	return true


## Lädt den Spielstand (oder beginnt neu), rechnet die Abwesenheit nach und speichert.
func start_from_save() -> bool:
	if not _load_defs():
		return false
	var r: SaveStore.LoadResult = SaveManager.load_game(defs)
	if _player_suspended and r.state != null:
		# Zurück aus einer Checkpoint-Partie: Die Zeit dort ist keine Abwesenheit.
		r.state.last_saved_unix = SaveManager.now_unix()
	_player_suspended = false
	player_game = true
	_begin(r.state, true)
	return true


## Beginnt ein neues Spiel. [param p_persist] = false: nie speichern (Werkzeuge).
func start_new(p_persist: bool) -> bool:
	if not _load_defs():
		return false
	player_game = false
	_begin(null, p_persist)
	return true


## Übernimmt einen vorbereiteten Spielstand ohne Offline-Rechnung (Werkzeuge, Debug).
func start_with_state(state: GameState, p_persist: bool) -> bool:
	if not _load_defs():
		return false
	state.last_saved_unix = SaveManager.now_unix()
	session = GameSession.new(defs, state, _seed())
	persist = p_persist
	_resume_clock()
	_start_telemetry("state")
	session_started.emit(session.offline)
	return true


## Beendet die laufende Partie ohne zu speichern (Tests, Werkzeuge).
func stop() -> void:
	session = null
	persist = false
	player_game = false
	_player_suspended = false
	frozen = false
	time_scale = 1.0
	telemetry = null
	set_process(false)


## Speichert sofort (falls erlaubt). Liefert OK oder den Fehler.
func save_now() -> Error:
	if session == null or not persist:
		return ERR_UNAVAILABLE
	var err: Error = SaveManager.save_game(session.state)
	session.mark_saved()
	saved.emit(err)
	return err


## Werkzeug-Klick (vom Picking der Welt). Gibt die gefällten Bäume zurück.
func click() -> float:
	if session == null:
		return 0.0
	var trees: float = session.click()
	if trees > 0.0:
		_heat(1)
		clicked.emit(trees)
		_emit_progress(session.poll_landmarks(), null)
	if session.poll_finished():
		_on_finished()
	return trees


## Button „Übertakten“ im Finale: heizt die Replikation an, ohne zu fällen. true, wenn die
## Klicks gewirkt haben (Finale läuft, keine Notabschaltung).
func overclock(clicks: int = 1) -> bool:
	if session == null or not session.finale().active or session.finale().is_shut_down():
		return false
	_heat(clicks)
	return true


## Beginnt nach dem Spielende eine neue Partie des Spielers (überschreibt den Spielstand).
func start_new_player_game() -> bool:
	if not _load_defs():
		return false
	var keep_persist: bool = persist
	player_game = true
	_begin(null, keep_persist)
	return true


## Umweltprüfer bestechen (Klick in der Welt oder im HUD). true bei Erfolg.
func bribe_inspector() -> bool:
	if session == null or not session.bribe_inspector():
		return false
	log_telemetry(TelemetryLog.EV_INSPECTOR)
	event_resolved.emit()
	return true


## Aktiven Widerstand bezahlen (HUD). true bei Erfolg.
func pay_resistance() -> bool:
	if session == null:
		return false
	var kind: String = session.state.resistance_kind
	if not session.pay_resistance():
		return false
	log_telemetry(TelemetryLog.EV_RESISTANCE, kind)
	_emit_events("", session.poll_resistance()[1], false)
	event_resolved.emit()
	return true


## Vom Shop nach einem erfolgreichen Kauf aufzurufen (der Kauf selbst läuft über
## [member GameSession.shop]); meldet [signal purchased]. [param what] = Art und ID
## (z. B. "producer:p1") und [param amount] = Stückzahl für die Telemetrie.
func notify_purchased(what: String = "", amount: int = 1) -> void:
	if session != null:
		log_telemetry(TelemetryLog.EV_PURCHASE, what, float(amount))
		purchased.emit()
		_emit_events("", "", session.poll_finale_start())


# --- Telemetrie ------------------------------------------------------------------------


## Schreibt eine Telemetrie-Zeile, falls eine Datei läuft.
func log_telemetry(event: String, detail: String = "", amount: float = 0.0) -> void:
	if telemetry == null or session == null:
		return
	var err: Error = telemetry.log_event(SaveManager.now_unix(), session, event, detail, amount)
	if err != OK:
		push_warning("GameManager: Telemetrie nicht schreibbar (%s)" % error_string(err))
		telemetry = null


## Telemetrie an- oder ausschalten (Debug-Menü). Die Einstellung wird nur in der Partie des
## Spielers gespeichert.
func set_telemetry_enabled(on: bool) -> void:
	if on == telemetry_enabled:
		return
	if not on:
		log_telemetry(TelemetryLog.EV_STOP, "telemetry_off")
		telemetry = null
	telemetry_enabled = on
	if on:
		_start_telemetry("telemetry_on")
	if player_game:
		var cfg: ConfigFile = ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("telemetry", "enabled", on)
		cfg.save(settings_path)


## Pfad der laufenden Telemetrie-Datei ("" = keine).
func telemetry_path() -> String:
	return telemetry.path if telemetry != null else ""


func _start_telemetry(reason: String) -> void:
	if not (player_game and telemetry_enabled and session != null):
		return
	if telemetry == null:
		var file_name: String = TelemetryLog.file_name_for(Time.get_datetime_dict_from_system())
		telemetry = TelemetryLog.new(telemetry_dir.path_join(file_name))
		TelemetryLog.prune(telemetry_dir, TelemetryLog.KEEP_FILES - 1)
	log_telemetry(TelemetryLog.EV_START, reason)
	if session.resumed and session.offline.seconds_counted > 0.0:
		log_telemetry(TelemetryLog.EV_OFFLINE, "", session.offline.seconds_counted)


# --- Debug-Menü (nur Debug-Builds, siehe src/ui/debug_menu.gd) ---------------------------


## Kapital × 10.
func debug_multiply_capital(factor: float = 10.0) -> void:
	if session != null:
		DebugTools.multiply_capital(session.state, factor)
		_after_debug("money_x%d" % roundi(factor))


## Spielzeit live vorspulen (es wird nichts gekauft).
func debug_skip(seconds: float) -> void:
	if session != null and not session.is_finished():
		DebugTools.skip_time(session.sim, session.state, seconds)
		_after_debug("skip_%ds" % roundi(seconds))


## Eine Einheit der nächsten Produzentenstufe schenken. Gibt deren ID zurück ("" = keine).
func debug_unlock_producer() -> String:
	if session == null:
		return ""
	var id: String = DebugTools.unlock_next_producer(defs, session.state)
	if id != "":
		_after_debug("unlock_" + id)
	return id


## An den Anfang der nächsten Aufstiegsstufe springen. Gibt die neue Stufe zurück (-1 = keine).
func debug_next_stage() -> int:
	if session == null:
		return -1
	var stage: int = DebugTools.jump_to_next_stage(session.state, defs.zoom_thresholds())
	if stage >= 0:
		_after_debug("stage_%d" % (stage + 1))
	return stage


## Debug-Zeitraffer setzen (1 = Echtzeit).
func set_time_scale(factor: float) -> void:
	time_scale = clampf(factor, 1.0, GameSession.MAX_SIM_SCALE)
	log_telemetry(TelemetryLog.EV_DEBUG, "time_scale", time_scale)


## Lädt einen Checkpoint. Die Partie des Spielers wird dabei nicht überschrieben: Eine
## Checkpoint-Partie speichert nie (zurück über [method start_from_save]).
func load_checkpoint(path: String) -> bool:
	if not _load_defs():
		return false
	var st: GameState = DebugTools.load_checkpoint(path, defs)
	if st == null:
		return false
	if persist and player_game:
		# Fortschritt seit dem letzten Autosave sichern, bevor die Partie ersetzt wird.
		save_now()
		_player_suspended = true
	start_with_state(st, false)
	log_telemetry(TelemetryLog.EV_DEBUG, "checkpoint:" + path.get_file())
	return true


## Speichert den aktuellen Stand als Checkpoint. OK oder der Fehler.
func save_checkpoint(path: String) -> Error:
	if session == null:
		return ERR_UNAVAILABLE
	var meta: Dictionary = {"source": "debug_menu", "play_time_s": session.state.play_time_s}
	var err: Error = DebugTools.save_checkpoint(session.state, path, SaveManager.now_unix(), meta)
	log_telemetry(TelemetryLog.EV_DEBUG, "checkpoint_saved:" + path.get_file())
	return err


func _after_debug(action: String) -> void:
	log_telemetry(TelemetryLog.EV_DEBUG, action)
	debug_applied.emit(action)
	ticked.emit()
	_emit_progress(session.poll_landmarks(), session.poll_report())
	var change: PackedStringArray = session.poll_resistance()
	_emit_events(change[0], change[1], session.poll_finale_start())
	if session.poll_finished():
		_on_finished()


func _begin(loaded: GameState, p_persist: bool) -> void:
	session = GameSession.start(defs, loaded, SaveManager.now_unix(), _seed())
	persist = p_persist
	_resume_clock()
	_start_telemetry("loaded" if session.resumed else "new")
	if session.resumed:
		print(
			(
				"GameManager: Spielstand geladen, Abwesenheit %.0f s (angerechnet %.0f s)"
				% [session.offline.seconds_away, session.offline.seconds_counted]
			)
		)
	save_now()
	session_started.emit(session.offline)


## Meldet erreichte Wahrzeichen und einen Quartalsbericht an UI und Telemetrie.
func _emit_progress(landmarks: Array[Defs.LandmarkDef], report: QuarterlyReport) -> void:
	for lm: Defs.LandmarkDef in landmarks:
		log_telemetry(TelemetryLog.EV_LANDMARK, lm.id)
		landmark_reached.emit(lm)
	if report != null:
		log_telemetry(TelemetryLog.EV_REPORT, str(report.quarter))
		quarterly_report.emit(report)


## Meldet Widerstände und den Beginn des Finales an UI und Telemetrie.
func _emit_events(started: String, ended: String, finale_now: bool) -> void:
	if ended != "":
		log_telemetry(TelemetryLog.EV_RESISTANCE_END, ended)
	if started != "":
		log_telemetry(TelemetryLog.EV_RESISTANCE_START, started)
	if started != "" or ended != "":
		resistance_changed.emit(started, ended)
	if finale_now:
		log_telemetry(TelemetryLog.EV_FINALE)
		finale_started.emit()


func _heat(clicks: int) -> void:
	if not session.finale().active:
		return
	var shut: bool = session.overclock(clicks)
	finale_heated.emit()
	if shut:
		log_telemetry(TelemetryLog.EV_SHUTDOWN, "", float(session.state.nano_shutdowns))
		finale_shutdown.emit()


func _resume_clock() -> void:
	_last_usec = Time.get_ticks_usec()
	_last_wall = SaveManager.now_unix()
	set_process(true)


func _on_finished() -> void:
	save_now()
	log_telemetry(TelemetryLog.EV_FINISHED)
	game_finished.emit()


func _load_defs() -> bool:
	if defs != null:
		return true
	var d: Defs = Defs.load_file()
	if not d.is_valid():
		push_error("GameManager: balance.json ungültig: %s" % "; ".join(d.errors))
		return false
	defs = d
	return true


## Seed der Ereignis-Zufallszahlen (nicht spielrelevant zu reproduzieren).
func _seed() -> int:
	return int(Time.get_ticks_usec() % 2_147_483_647)

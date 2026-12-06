extends Node
## Autoload „GameManager“: dünne Hülle um [GameSession] (Plan 3.2).
##
## - misst die Echtzeit über [method Time.get_ticks_usec] und reicht sie an den Core weiter
##   (10-Hz-Takt, Offline-Rechnung, Spielende-Erkennung liegen in src/core/)
## - lädt beim Start den Spielstand über den SaveManager und rechnet die Abwesenheit nach
## - speichert alle 30 s (Autosave-Uhr im Core), beim Schließen des Fensters und beim Ende
##
## Koop-Fundament (M5.6, `docs/MULTIPLAYER.md` R2/R9): Spieleraktionen kommen als Befehle
## ([GameCommand]) über [method submit]; der GameManager setzt Absender, laufende Nummer und
## Takt und wendet sie im Einzelspiel bzw. beim Host sofort an ([method GameSession.apply]).
## Alle Signale unten (außer [signal session_started], [signal ticked] und [signal saved])
## entstehen aus genau einem Ereignistyp des Cores ([method dispatch_events]).
##
## Startet NICHT von selbst: Das Hauptmenü ([App], M5.6b) ruft [method start_player_slot], eine
## allein gestartete Spielszene [method ensure_started]. So laden
## GUT-Tests, der Balancing-Simulator und Werkzeuge (die das Autoload ebenfalls bekommen)
## nie den Spielstand des Spielers. Werkzeuge rufen [method start_new] mit persist = false.

## Partie gestartet (neu oder geladen). [param offline] = Ergebnis der Offline-Rechnung.
signal session_started(offline: Simulation.OfflineResult)
## Mindestens ein 10-Hz-Schritt wurde simuliert (HUD aktualisieren).
signal ticked
## Endlos-Ereignis: [param what] = start, upgrade oder achievement ([param id] = Erfolgs-ID).
signal endless_changed(what: String, id: String)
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
## Das Kettenzug-Finale hat begonnen (erste Kettenrodung, genau einmal je Partie).
signal finale_started
## Die Wärmelast hat die Kettenriss ausgelöst.
signal finale_shutdown
## Ein Klick hat die Replikation angeheizt (Wärmelast geändert).
signal finale_heated
## Der Wald ist leer (genau einmal pro Partie).
signal game_finished
## Welt-Delta eines Schlags ([param event] = Ereignis `felled` mit Zellen und Schneise).
signal world_changed(event: Dictionary)
## Ein Spieler ist ein- oder ausgestiegen ([param player], Instanz-ID [param vehicle]).
signal seat_changed(player: String, vehicle: String)
## Handholz (M5.7 Teil 2): Ereignis `hand_logs` (player, what, count, earned, carried, truck).
signal hand_logs_changed(event: Dictionary)
## Charakter-Ereignis (M6 Teil 1): `consume` (Verbrauchsgut eingenommen), `gym`, `exhausted` …
signal character_changed(event: Dictionary)
## Gegenwind: eine Störung hat begonnen, geendet oder wurde behoben (Ereignis `incident`).
signal incident_changed(event: Dictionary)
## Lose sind aus der Röhre in den Schacht gefallen (B8: treibt die Fall-Animation), Anzahl.
signal tube_dropped(lots: int)
## Ein Speichervorgang ist abgeschlossen.
signal saved(error: Error)
## Eine Debug-Aktion hat den Spielstand verändert ([param action] = Kurzname).
signal debug_applied(action: String)
## Konzession erneuert (Paket B12) bzw. Besetzung wieder eingestellt: Nutzlast des Ereignisses.
signal world_reset(event: Dictionary)
signal world_rehired(event: Dictionary)

## Einstellungen außerhalb des Spielstands (Telemetrie an/aus, Spieler-ID der Installation).
const SETTINGS_PATH: String = "user://settings.cfg"
## Signal je Ereignistyp (Regel R9: jedes Signal aus genau einem Ereignistyp).
const SIGNAL_OF_EVENT: Dictionary[String, String] = {
	GameEvent.CLICKED: "clicked",
	GameEvent.PURCHASED: "purchased",
	GameEvent.RESOLVED: "event_resolved",
	GameEvent.OFFLINE: "offline_applied",
	GameEvent.LANDMARK: "landmark_reached",
	GameEvent.REPORT: "quarterly_report",
	GameEvent.RESISTANCE: "resistance_changed",
	GameEvent.FINALE_STARTED: "finale_started",
	GameEvent.FINALE_SHUTDOWN: "finale_shutdown",
	GameEvent.FINALE_HEATED: "finale_heated",
	GameEvent.FINISHED: "game_finished",
	GameEvent.DEBUG: "debug_applied",
	GameEvent.FELLED: "world_changed",
	GameEvent.SEAT: "seat_changed",
	GameEvent.HAND_LOGS: "hand_logs_changed",
	GameEvent.CHARACTER: "character_changed",
	GameEvent.ENDLESS: "endless_changed",
	GameEvent.INCIDENT: "incident_changed",
	GameEvent.TUBE_DROP: "tube_dropped",
	GameEvent.WORLD_RESET: "world_reset",
	GameEvent.WORLD_REHIRE: "world_rehired",
}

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
## Spieler-ID dieser Installation (zufällig, einmal erzeugt, in settings.cfg; R10). Die Partie
## des Spielers führt sie als Host eines neuen Spiels; Werkzeuge und Tests nutzen
## [constant PlayerState.DEFAULT_ID].
var installation_id: String = PlayerState.DEFAULT_ID
## Laufende Nummer der eigenen Befehle.
var _cmd_seq: int = 0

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
	var finished: bool = dispatch_events(r.events)
	if r.autosave_due and not finished:
		save_now()
	if telemetry != null and telemetry.advance(real_dt):
		log_telemetry(TelemetryLog.EV_SAMPLE)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED:
			shutdown()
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
	_ensure_installation_id()
	return start_from_save()


## Liest die Spieler-ID der Installation aus settings.cfg bzw. erzeugt sie einmal zufällig
## (keine Hardware-Daten, kein Konto; `docs/MULTIPLAYER.md` 1.4).
func _ensure_installation_id() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(settings_path)
	var v: Variant = cfg.get_value("player", "id", "")
	if typeof(v) == TYPE_STRING and PlayerState.is_valid_id(v as String):
		installation_id = v
		return
	installation_id = "p-" + Crypto.new().generate_random_bytes(6).hex_encode()
	cfg.set_value("player", "id", installation_id)
	cfg.save(settings_path)


## Hauptmenü (M5.6b): Partie des Spielers auf Platz [param slot] laden bzw. dort neu beginnen
## ([param fresh] = true überschreibt den Platz; die Warnung davor zeigt das Menü). Eine noch
## laufende Partie des Spielers wird vorher gesichert. Liefert false bei ungültigem Platz.
func start_player_slot(slot: int, fresh: bool) -> bool:
	if not SaveSlots.is_valid(slot) or not _load_defs():
		return false
	if session != null and player_game:
		save_now()
	SaveManager.prepare_player_slots(settings_path)
	_ensure_installation_id()
	SaveManager.use_slot(slot)
	SaveManager.remember_slot(settings_path)
	if fresh:
		SaveManager.slots.delete(slot)
	_player_suspended = false
	return start_from_save()


## Zurück ins Hauptmenü (M5.6b): sichert die Partie des Spielers, schreibt das Telemetrie-Ende
## und beendet die Partie (danach läuft keine Simulation mehr, siehe [method stop]).
func leave_to_menu() -> void:
	shutdown("menu")
	stop()


## Vor dem Beenden bzw. dem Wechsel ins Hauptmenü: sichern und das Telemetrie-Ende schreiben.
func shutdown(reason: String = "") -> void:
	save_now()
	log_telemetry(TelemetryLog.EV_STOP, reason)


## Spieldaten laden, falls noch nicht geschehen (Hauptmenü braucht sie für die Platz-Infos).
func ensure_defs() -> bool:
	return _load_defs()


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
	session = GameSession.new(defs, state)
	persist = p_persist
	_resume_clock()
	_start_telemetry("state")
	session_started.emit(session.offline)
	_resume_clock()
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


## Spieler-ID, unter der diese Instanz Befehle schickt (der Host der laufenden Partie).
func local_player() -> String:
	return session.state.host_player if session != null else installation_id


## Schickt einen Befehl ([GameCommand]) ab: Absender, laufende Nummer und Takt werden gesetzt,
## im Einzelspiel bzw. beim Host sofort angewendet ([method GameSession.apply]); die dabei
## entstandenen Ereignisse gehen als Signale an Welt, HUD, Ton und Telemetrie. Später (M6.5)
## schickt ein Client den Befehl stattdessen an den Host; der Aufrufer merkt keinen Unterschied.
func submit(cmd: Dictionary) -> CommandResult:
	if session == null:
		return CommandResult.fail(CommandResult.NOT_POSSIBLE)
	_cmd_seq += 1
	cmd["player"] = local_player()
	cmd["seq"] = _cmd_seq
	cmd["tick"] = session.state.sim_tick
	var r: CommandResult = session.apply(cmd)
	dispatch_events(r.events)
	return r


## Werkzeuge und Tests nach direkten Zustandsänderungen: Partie nachführen
## ([method GameSession.refresh]) und die Ereignisse melden.
func flush_events() -> void:
	if session != null:
		dispatch_events(session.refresh())


## Meldet Ereignisse des Cores als Signale (je Signal genau ein Ereignistyp, siehe
## [constant SIGNAL_OF_EVENT]) und an die Telemetrie. true, wenn dabei das Spiel endete.
func dispatch_events(events: Array[Dictionary]) -> bool:
	var finished: bool = false
	for e: Dictionary in events:
		var type: String = GameEvent.type_of(e)
		match type:
			GameEvent.CLICKED:
				clicked.emit(GameEvent.number(e, "trees"))
			GameEvent.PURCHASED:
				log_telemetry(
					TelemetryLog.EV_PURCHASE,
					GameEvent.text(e, "what"),
					GameEvent.number(e, "amount")
				)
				purchased.emit()
			GameEvent.RESOLVED:
				if GameEvent.text(e, "what") == "inspector":
					log_telemetry(TelemetryLog.EV_INSPECTOR)
				else:
					log_telemetry(TelemetryLog.EV_RESISTANCE, GameEvent.text(e, "kind"))
				event_resolved.emit()
			GameEvent.OFFLINE:
				log_telemetry(
					TelemetryLog.EV_OFFLINE, "pause", GameEvent.number(e, "seconds_counted")
				)
				offline_applied.emit(session.offline if session != null else null)
			GameEvent.LANDMARK:
				var lm: Defs.LandmarkDef = _landmark(GameEvent.text(e, "id"))
				if lm != null:
					log_telemetry(TelemetryLog.EV_LANDMARK, lm.id)
					landmark_reached.emit(lm)
			GameEvent.ENDLESS:
				endless_changed.emit(GameEvent.text(e, "what"), GameEvent.text(e, "id"))
			GameEvent.REPORT:
				var rep: QuarterlyReport = QuarterlyReport.from_dict(e.get("report", {}))
				log_telemetry(TelemetryLog.EV_REPORT, str(rep.quarter))
				quarterly_report.emit(rep)
			GameEvent.RESISTANCE:
				var started: String = GameEvent.text(e, "started")
				var ended: String = GameEvent.text(e, "ended")
				if ended != "":
					log_telemetry(TelemetryLog.EV_RESISTANCE_END, ended)
				if started != "":
					log_telemetry(TelemetryLog.EV_RESISTANCE_START, started)
				resistance_changed.emit(started, ended)
			GameEvent.FINALE_STARTED:
				log_telemetry(TelemetryLog.EV_FINALE)
				finale_started.emit()
			GameEvent.FINALE_HEATED:
				finale_heated.emit()
			GameEvent.FINALE_SHUTDOWN:
				if session != null:
					log_telemetry(TelemetryLog.EV_SHUTDOWN, "", float(session.state.pull_snaps))
				finale_shutdown.emit()
			GameEvent.FINISHED:
				finished = true
				_on_finished()
			GameEvent.DEBUG:
				log_telemetry(TelemetryLog.EV_DEBUG, GameEvent.text(e, "action"))
				debug_applied.emit(GameEvent.text(e, "action"))
				ticked.emit()
			GameEvent.FELLED:
				world_changed.emit(e)
			GameEvent.HAND_LOGS:
				hand_logs_changed.emit(e)
			GameEvent.CHARACTER:
				character_changed.emit(e)
			GameEvent.INCIDENT:
				incident_changed.emit(e)
			GameEvent.TUBE_DROP:
				tube_dropped.emit(roundi(GameEvent.number(e, "lots")))
			GameEvent.WORLD_RESET:
				world_reset.emit(e)
			GameEvent.WORLD_REHIRE:
				world_rehired.emit(e)
			GameEvent.SEAT:
				seat_changed.emit(GameEvent.text(e, "player"), GameEvent.text(e, "vehicle"))
	return finished


## Beginnt nach dem Spielende eine neue Partie des Spielers (überschreibt den Spielstand).
func start_new_player_game() -> bool:
	if not _load_defs():
		return false
	var keep_persist: bool = persist
	player_game = true
	_begin(null, keep_persist)
	return true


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


func _begin(loaded: GameState, p_persist: bool) -> void:
	var host_id: String = installation_id if player_game else PlayerState.DEFAULT_ID
	# Neues Spiel des Spielers: Ereignis-Zufall aus der Spieler-ID der Installation (nicht aus
	# der Uhr, R5); Werkzeuge und Tests behalten den festen Startwert. Geladene Stände führen
	# ihren gespeicherten Zustand fort.
	var new_seed: int = 0
	if loaded == null and player_game and host_id != PlayerState.DEFAULT_ID:
		new_seed = maxi(hash(host_id) & 0x7FFFFFFF, 1)
	session = GameSession.start(defs, loaded, SaveManager.now_unix(), new_seed, host_id)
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
	# Der Neuaufbau der Welt nach session_started kann dauern (langsamer PC, Last); diese Zeit
	# ist keine Abwesenheit und darf beim nächsten Bild keinen Offline-Dialog auslösen.
	_resume_clock()


func _landmark(id: String) -> Defs.LandmarkDef:
	if defs == null:
		return null
	for lm: Defs.LandmarkDef in defs.landmarks:
		if lm.id == id:
			return lm
	return null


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

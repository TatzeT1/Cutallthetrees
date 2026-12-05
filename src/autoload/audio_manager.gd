extends Node
## Autoload „AudioManager“ (M5 Schritt 4): Busse, Lautstärke-Regler (gespeichert), Geräusche,
## Musik-Playlist und Regenwald-Ambiente. Die Entscheidungen (welcher Pegel, welches Stück,
## welcher Ausschnitt) trifft der Core ([AudioMix], [MusicPlan], [AudioCues]); hier werden
## sie nur auf Godot-Busse und -Player umgesetzt.
##
## - Busse Master ← Music, SFX, Ambience; Regler 0..1 in user://settings.cfg, Abschnitt [audio]
## - Geräusche: Werkzeug-Treffer, Baumfall (3D am Aufprallort), Kaufen, Erfolg,
##   Quartalsbericht, Widerstand, Finale, UI-Klick (jeder Button im Baum, automatisch)
## - Musik: zwei Player mit Überblendung, Stückwahl und Pausen aus [MusicPlan]
## - Ambiente: Regenwald, Vögel und Rufe als Schleifen, Pegel nach Waldanteil und Höhe
## - Endsequenz: Musik, Ambiente und Brummen blenden aus (Stille)
##
## Den Spielzustand liest [method snapshot] über den GameManager; Dialoge und Augenhöhe
## liefert die Hauptszene über [member dialog_probe] und [member height_probe]. Tests rufen
## [method update_mix] mit einer eigenen [AudioMix.Snapshot] auf.

## Ein Geräusch wurde ausgelöst (für Tests und den Smoke-Test).
signal cue_played(id: String)

const SETTINGS_SECTION: String = "audio"
## Abstand der Misch-Aktualisierung (s).
const MIX_INTERVAL: float = 0.25
## Stimmen: 2D-Geräusche und 3D-Geräusche (Konzept 5.5: höchstens 8 Stimmen in der Welt).
const VOICES_2D: int = 10
const VOICES_3D: int = 5
## 3D-Schleifen an den Crews (M5.5 Teil 4): Kettensäge, Fällkopf, Motor, Drohne. Zusammen mit
## den einmaligen 3D-Stimmen höchstens 8 gleichzeitig (Konzept 5.5).
const CREW_LOOPS: int = 3
## Überblend-Tempo (Pegel je Sekunde): Musik, Ambiente, Endsequenz (schneller aus).
const MUSIC_FADE_RATE: float = 0.7
const AMBIENCE_FADE_RATE: float = 0.35
const END_FADE_RATE: float = 0.5
## Ausklingen am Ende eines Ausschnitts (s).
const CLIP_FADE_S: float = 0.06
## 3D-Geräusche: Bezugsabstand und Höchstreichweite (m).
const UNIT_SIZE_3D: float = 12.0
const MAX_DISTANCE_3D: float = 260.0
## Motorton: Überblend-Tempo der Schichten (Pegel je Sekunde).
const ENGINE_FADE_RATE: float = 3.0

## Einstellungsdatei (Tests und Smoke-Test setzen einen eigenen Pfad).
var settings_path: String = "user://settings.cfg"
var volumes: AudioMix.Volumes = AudioMix.Volumes.new()
## Liefert true, solange ein Dialog oder Menü offen ist (setzt die Hauptszene, [method attach]).
var dialog_probe: Callable = Callable()
## Liefert die Augenhöhe der Kamera in m (setzt die Hauptszene, [method attach]).
var height_probe: Callable = Callable()
## Liefert den Anteil stehenden Waldes im 150-m-Umkreis (0..1; M5.5 Teil 4, Konzept 5.6) oder
## einen negativen Wert, wenn unbekannt (dann zählt der Fortschritt).
var forest_probe: Callable = Callable()
## Liefert die Stimmungs-Signale der Szene als Bitmaske aus [MusicMood] (Shop offen, Bau-Modus,
## Fahrzeug/Flug, Abspann; M6 Teil 5). Ohne Sonde bleibt die Musik ruhig.
var mood_probe: Callable = Callable()
## false: [method _process] baut keine Momentaufnahme (Tests steuern [method update_mix]).
var auto_mix: bool = true
## false: Spielszenen melden sich nicht an, es bleibt still (Screenshot-Werkzeug).
var enabled: bool = true

var _cache: Dictionary[String, AudioStream] = {}
var _voices_2d: Array[AudioStreamPlayer] = []
var _voices_3d: Array[AudioStreamPlayer3D] = []
## Abschaltzeit (ms seit Start) je Stimme mit Ausschnitt, 0 = bis zum Ende.
var _stop_at: Dictionary[Node, int] = {}
var _next_2d: int = 0
var _next_3d: int = 0
var _last_played: Dictionary[String, int] = {}
var _counts: Dictionary[String, int] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _mix_acc: float = 0.0

## Musik: zwei Player (A/B) mit eigenem Pegel und Ziel.
var _music: Array[AudioStreamPlayer] = []
var _music_gain: PackedFloat32Array = [0.0, 0.0]
var _music_target: PackedFloat32Array = [0.0, 0.0]
var _music_ids: PackedStringArray = ["", ""]
var _music_active: int = 0
var _music_gap_left: float = 0.0
var _music_last: String = ""
var _context: MusicPlan.Context = MusicPlan.Context.SILENT
var _level: float = 0.0
var _gap: float = 0.0
var _candidates: PackedStringArray = []
## true während der Pause zwischen zwei Stücken.
var _music_waiting: bool = false
## Entprellt „treibend“ (Bau-Modus, Fahrzeug), damit kurze Wechsel die Musik nicht tauschen.
var _drive_filter: MusicMood.Filter = MusicMood.Filter.new()

## Ambiente-Schleifen (Grund, Vögel, Rufe) und Finale-Brummen.
var _ambience: Array[AudioStreamPlayer] = []
var _ambience_gain: PackedFloat32Array = [0.0, 0.0, 0.0]
var _ambience_target: PackedFloat32Array = [0.0, 0.0, 0.0]
var _hum: AudioStreamPlayer = null
var _hum_gain: float = 0.0
var _hum_target: float = 0.0
## Regen-Schleife (M5.13 Punkt 4): Pegel 0..1 und Ziel.
var _rain: AudioStreamPlayer = null
var _rain_gain: float = 0.0
var _rain_target: float = 0.0
var _fade_rate_scale: float = 1.0
## Motorton am eigenen Fahrzeug (M5.5 Teil 3; Schichten seit Playtest-Runde 2, Paket A):
## Leerlauf, Last, Reifen, Fahrtwind. [EngineSound] rechnet Drehzahl und Pegel; die Player
## blenden mit [constant ENGINE_FADE_RATE] dorthin.
var _engine: AudioStreamPlayer = null
var _engine_load: AudioStreamPlayer = null
var _tires: AudioStreamPlayer = null
var _wind: AudioStreamPlayer = null
var _engine_kind: String = ""
## Pegel je Schicht (Leerlauf, Last, Reifen, Wind): aktuell und Ziel.
var _engine_gain: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _engine_state: EngineSound = EngineSound.new()
var _engine_gas: float = 0.0
var _engine_speed_frac: float = 0.0
var _engine_speed: float = 0.0
var _engine_ground: bool = true
## Crew-Schleifen (3D) und ihre aktuelle Art ("" = aus).
var _crew: Array[AudioStreamPlayer3D] = []
var _crew_kinds: PackedStringArray = ["", "", ""]
## true nach [method stop_all] (Programmende): nichts wird mehr gespielt.
var _shut_down: bool = false
## true, solange eine Spielszene angemeldet ist ([method attach]). Ohne sie bleibt es still
## (GUT-Tests, Simulator und Werkzeuge ohne Hauptszene spielen keinen Ton).
var _attached: bool = false
var _owner_id: int = 0
## true, solange das Hauptmenü angemeldet ist ([method attach_menu], M5.6b).
var _menu: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Fenster schließen: erst die Wiedergaben anhalten, dann beenden (siehe quit_tree).
	get_tree().auto_accept_quit = false
	_rng.seed = 20261128
	ensure_buses()
	load_settings()
	_build_players()
	get_tree().node_added.connect(_on_node_added)
	GameManager.purchased.connect(play.bind(AudioCues.BUY))
	GameManager.event_resolved.connect(play.bind(AudioCues.RESOLVED))
	GameManager.landmark_reached.connect(_on_landmark)
	GameManager.quarterly_report.connect(_on_report)
	GameManager.resistance_changed.connect(_on_resistance)
	GameManager.incident_changed.connect(_on_incident)
	GameManager.finale_started.connect(play.bind(AudioCues.FINALE_START))
	GameManager.finale_shutdown.connect(play.bind(AudioCues.FINALE_SHUTDOWN))
	GameManager.game_finished.connect(_on_game_finished)


## Beim Beenden alle Player anhalten und Streams freigeben, sonst hält der AudioServer
## laufende Wiedergaben über das Programmende hinaus (Meldung „resources still in use“).
func _exit_tree() -> void:
	stop_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_tree(0)


func stop_all() -> void:
	for child: Node in get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stop()
			(child as AudioStreamPlayer).stream = null
		elif child is AudioStreamPlayer3D:
			(child as AudioStreamPlayer3D).stop()
			(child as AudioStreamPlayer3D).stream = null
	_stop_at.clear()
	_cache.clear()
	_shut_down = true


## Beendet das Programm, nachdem alle Wiedergaben angehalten sind (der AudioServer gibt
## sie erst im nächsten Mischschritt frei). Werkzeuge und das Fenster-Schließen gehen hier
## durch, damit beim Beenden keine Ressourcen-Warnungen entstehen.
func quit_tree(code: int = 0) -> void:
	stop_all()
	# Einige Bilder und eine kurze Pause, damit der Misch-Thread die Wiedergaben freigibt.
	for _i: int in 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.3, true, false, true).timeout
	get_tree().quit(code)


## Meldet die Spielszene [param scene] an: ab jetzt laufen Geräusche, Musik und Ambiente.
## Die Sonden liefern „Dialog offen“ (bool) und die Augenhöhe (float).
func attach(
	scene: Object, p_dialog: Callable = Callable(), p_height: Callable = Callable()
) -> void:
	if not enabled:
		return
	_owner_id = scene.get_instance_id() if scene != null else 0
	dialog_probe = p_dialog
	height_probe = p_height
	_menu = false
	_attached = true


## Meldet das Hauptmenü [param scene] an (M5.6b): Menümusik und Regenwald-Ambiente ohne Partie.
func attach_menu(scene: Object) -> void:
	attach(scene)
	if _attached:
		_menu = true


## true, solange das Hauptmenü angemeldet ist.
func is_menu() -> bool:
	return _attached and _menu


## Meldet die Spielszene [param scene] ab (nur wenn sie noch angemeldet ist): alles
## verstummt sofort, die Streams bleiben im Speicher.
func detach(scene: Object) -> void:
	var id: int = scene.get_instance_id() if scene != null else 0
	if not _attached or id != _owner_id:
		return
	_owner_id = 0
	dialog_probe = Callable()
	height_probe = Callable()
	forest_probe = Callable()
	mood_probe = Callable()
	_drive_filter.reset()
	_attached = false
	_menu = false
	for child: Node in get_children():
		_stop_voice(child)
	_stop_at.clear()
	for i: int in 2:
		_music_gain[i] = 0.0
		_music_target[i] = 0.0
		_music_ids[i] = ""
	for i: int in _ambience.size():
		_ambience_gain[i] = 0.0
		_ambience_target[i] = 0.0
	_hum_gain = 0.0
	_hum_target = 0.0
	_engine_gain = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	_engine_kind = ""
	_engine_state.reset("")
	_engine_gas = 0.0
	_crew_kinds = PackedStringArray(["", "", ""])
	_music_waiting = false
	_candidates = PackedStringArray()
	_context = MusicPlan.Context.SILENT


func is_attached() -> bool:
	return _attached


func _process(delta: float) -> void:
	if _shut_down or not _attached:
		return
	_mix_acc += delta
	if auto_mix and _mix_acc >= MIX_INTERVAL:
		_mix_acc = 0.0
		update_mix(snapshot())
	advance(delta)


# --- Busse und Regler -------------------------------------------------------------------


## Legt die Busse Music, SFX und Ambience an (falls sie fehlen), alle senden an Master.
func ensure_buses() -> void:
	for id: String in [AudioMix.VOL_MUSIC, AudioMix.VOL_SFX, AudioMix.VOL_AMBIENCE]:
		var bus: String = AudioMix.bus_name(id)
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, AudioMix.BUS_MASTER)


## Regler [param id] (siehe [constant AudioMix.VOLUME_IDS]) auf [param v] 0..1 setzen und
## sofort auf den Bus anwenden. Gespeichert wird mit [method save_settings].
func set_volume(id: String, v: float) -> void:
	volumes.set_value(id, v)
	_apply_bus(id)


func volume(id: String) -> float:
	return volumes.get_value(id)


## Lautstärke eines Busses in dB (wie gerade eingestellt).
func bus_db(id: String) -> float:
	var idx: int = AudioServer.get_bus_index(AudioMix.bus_name(id))
	return AudioServer.get_bus_volume_db(idx) if idx >= 0 else AudioMix.SILENCE_DB


func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var d: Dictionary = {}
	if cfg.load(settings_path) == OK and cfg.has_section(SETTINGS_SECTION):
		for key: String in cfg.get_section_keys(SETTINGS_SECTION):
			d[key] = cfg.get_value(SETTINGS_SECTION, key)
	volumes = AudioMix.Volumes.from_dict(d)
	for id: String in AudioMix.VOLUME_IDS:
		_apply_bus(id)


## Schreibt die Regler in die Einstellungsdatei; andere Abschnitte (z. B. Telemetrie)
## bleiben erhalten.
func save_settings() -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(settings_path)
	var d: Dictionary = volumes.to_dict()
	for id: String in d:
		cfg.set_value(SETTINGS_SECTION, id, d[id])
	return cfg.save(settings_path)


func _apply_bus(id: String) -> void:
	var idx: int = AudioServer.get_bus_index(AudioMix.bus_name(id))
	if idx < 0:
		return
	var v: float = volumes.get_value(id)
	AudioServer.set_bus_volume_db(idx, AudioMix.slider_to_db(v))
	AudioServer.set_bus_mute(idx, v <= 0.0)


# --- Geräusche --------------------------------------------------------------------------


## Spielt Cue [param id] (siehe [AudioCues]); [param at] ist der Ort für 3D-Cues
## (null = ohne Raumklang). false, wenn der Cue unbekannt ist oder zu kurz nach dem
## letzten Mal käme. [param pitch_mult] hebt die Tonhöhe (Serie im Gym-Minigame).
func play(id: String, at: Variant = null, pitch_mult: float = 1.0) -> bool:
	if _shut_down or not _attached:
		return false
	if not AudioCues.has_cue(id):
		push_warning("AudioManager: unbekannter Cue %s" % id)
		return false
	var now: int = Time.get_ticks_msec()
	var last: int = _last_played.get(id, -1_000_000)
	if now - last < int(AudioCues.min_interval(id) * 1000.0):
		return false
	var shot: AudioCues.Shot = AudioCues.resolve(id, _rng.randf(), _rng.randf(), _rng.randf())
	var stream: AudioStream = _stream(shot.path)
	if stream == null:
		return false
	_last_played[id] = now
	_counts[id] = _counts.get(id, 0) + 1
	var from: float = minf(shot.from_s, maxf(stream.get_length() - 0.05, 0.0))
	if shot.positional and at is Vector3:
		var p3: AudioStreamPlayer3D = _voices_3d[_next_3d]
		_next_3d = (_next_3d + 1) % _voices_3d.size()
		p3.stream = stream
		p3.global_position = at as Vector3
		p3.volume_db = shot.volume_db
		p3.pitch_scale = shot.pitch * pitch_mult
		p3.play(from)
		_set_stop(p3, shot.length_s, shot.pitch * pitch_mult, now)
	else:
		var p: AudioStreamPlayer = _voices_2d[_next_2d]
		_next_2d = (_next_2d + 1) % _voices_2d.size()
		p.stream = stream
		p.volume_db = shot.volume_db
		p.pitch_scale = shot.pitch * pitch_mult
		p.play(from)
		_set_stop(p, shot.length_s, shot.pitch * pitch_mult, now)
	cue_played.emit(id)
	return true


## Regen-Pegel 0..1 (M5.13 Punkt 4); die Schleife blendet auf den Ambiente-Bus ein bzw. aus.
func set_rain(level: float) -> void:
	_rain_target = clampf(level, 0.0, 1.0)


## Aktueller Regen-Pegel (Tests).
func rain_gain() -> float:
	return _rain_gain


## Donner eines Blitzes in [param dist_m] Entfernung: Variante und Pegel nach Entfernung.
func play_thunder(dist_m: float) -> bool:
	if _shut_down or not _attached:
		return false
	var cue: Dictionary = AudioCues.CUES[AudioCues.THUNDER]
	var vars: Array = cue["variants"]
	var idx: int = clampi(AudioCues.thunder_variant(dist_m), 0, vars.size() - 1)
	var now: int = Time.get_ticks_msec()
	if (
		now - _last_played.get(AudioCues.THUNDER, -1_000_000)
		< int(AudioCues.min_interval(AudioCues.THUNDER) * 1000.0)
	):
		return false
	var stream: AudioStream = _stream(str((vars[idx] as Dictionary)["path"]))
	if stream == null:
		return false
	_last_played[AudioCues.THUNDER] = now
	_counts[AudioCues.THUNDER] = _counts.get(AudioCues.THUNDER, 0) + 1
	var p: AudioStreamPlayer = _voices_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _voices_2d.size()
	p.stream = stream
	var base_db: float = (vars[idx] as Dictionary)["db"]
	p.volume_db = base_db + AudioCues.thunder_db(dist_m)
	p.pitch_scale = 1.0
	p.play()
	_stop_at.erase(p)
	cue_played.emit(AudioCues.THUNDER)
	return true


## Werkzeug-Treffer (Axt, Motorsäge, Fällkopf, Tablet).
func play_tool_hit(kind: ToolSwing.Kind) -> bool:
	return play(AudioCues.tool_cue(kind))


## Ein Baum schlägt bei [param pos] auf; [param strength] 0..1 (Baumhöhe) macht ihn lauter.
func play_tree_fall(pos: Vector3, strength: float) -> bool:
	if not play(AudioCues.TREE_FALL, pos):
		return false
	var p3: AudioStreamPlayer3D = _voices_3d[(_next_3d - 1 + _voices_3d.size()) % _voices_3d.size()]
	p3.volume_db += lerpf(-6.0, 0.0, clampf(strength, 0.0, 1.0))
	return true


## Wie oft Cue [param id] seit dem Start gespielt wurde.
func played_count(id: String) -> int:
	return _counts.get(id, 0)


func _set_stop(p: Node, length_s: float, pitch: float, now: int) -> void:
	if length_s > 0.0:
		_stop_at[p] = now + int(length_s / maxf(pitch, 0.01) * 1000.0)
	else:
		_stop_at.erase(p)


func _stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = load(path) as AudioStream
	if s == null:
		push_error("AudioManager: %s nicht ladbar" % path)
	_cache[path] = s
	return s


func _loop_stream(path: String) -> AudioStream:
	var s: AudioStream = _stream(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamWAV:
		# Schleifen-WAVs sind im Import vorwärts geloopt (edit/loop_mode); sonst hier nachholen.
		var w: AudioStreamWAV = s as AudioStreamWAV
		if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = roundi(w.get_length() * float(w.mix_rate))
	return s


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.has_meta("silent"):
		var b: BaseButton = node as BaseButton
		if not b.pressed.is_connected(_on_button_pressed):
			b.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play(AudioCues.UI_CLICK)


func _on_landmark(_landmark: Defs.LandmarkDef) -> void:
	play(AudioCues.SUCCESS)


func _on_report(_report: QuarterlyReport) -> void:
	play(AudioCues.REPORT)


func _on_resistance(started: String, _ended: String) -> void:
	if started != "":
		play(AudioCues.RESISTANCE)


## Gegenwind: eine neue Störung klingt wie ein neuer Widerstand (ein kurzer Warnton).
func _on_incident(event: Dictionary) -> void:
	if GameEvent.text(event, "what") == "start":
		play(AudioCues.RESISTANCE)


func _on_game_finished() -> void:
	update_mix(snapshot())


# --- Musik und Ambiente -----------------------------------------------------------------


## Momentaufnahme aus GameManager, Dialog-, Höhen- und Stimmungs-Sonde (wird alle
## [constant MIX_INTERVAL] s aufgerufen; die Entprellung zählt in diesen Schritten).
func snapshot() -> AudioMix.Snapshot:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	s.running = GameManager.is_running()
	s.title_menu = _menu
	if dialog_probe.is_valid():
		s.dialog_open = dialog_probe.call() as bool
	if height_probe.is_valid():
		s.eye_height = height_probe.call() as float
	if forest_probe.is_valid():
		s.local_forest = forest_probe.call() as float
	var flags: int = mood_probe.call() as int if mood_probe.is_valid() else 0
	s.shop_open = (flags & MusicMood.FLAG_SHOP) != 0
	s.credits = (flags & MusicMood.FLAG_CREDITS) != 0
	s.driving = _drive_filter.update(MusicMood.wants_drive(flags), MIX_INTERVAL)
	if not s.running:
		return s
	var session: GameSession = GameManager.session
	s.finished = session.is_finished()
	s.tier = session.tier()
	s.progress = WorldMood.progress_of(session.state.felled, session.defs.target_trees)
	s.inspector_visible = session.events().inspector_visible
	var fin: GameSession.FinaleStatus = session.finale()
	s.finale_active = fin.active
	s.finale_heat = fin.heat
	return s


## Setzt Musik, Ambiente und Finale-Brummen auf den Zustand [param snap] (Ziele; die
## Überblendung läuft in [method advance]).
func update_mix(snap: AudioMix.Snapshot) -> void:
	if _shut_down or not _attached:
		return
	_context = MusicPlan.context_for(snap)
	var phase: MusicPlan.Phase = MusicPlan.phase_for_tier(snap.tier)
	var candidates: PackedStringArray = MusicPlan.pool(_context, phase)
	_level = MusicPlan.level(_context, snap.progress)
	_gap = MusicPlan.gap_s(_context, snap.progress)
	_fade_rate_scale = (
		END_FADE_RATE / MUSIC_FADE_RATE if _context == MusicPlan.Context.ENDED else 1.0
	)
	var current: String = _music_ids[_music_active]
	var playing: bool = _music[_music_active].playing
	if candidates.is_empty():
		_music_target[0] = 0.0
		_music_target[1] = 0.0
	elif (current == "" and not _music_waiting) or MusicPlan.must_switch(_context, phase, current):
		_start_track(MusicPlan.pick_next(candidates, _music_last, _rng.randf()))
	elif playing:
		_music_target[_music_active] = _level
	if _music_waiting:
		_music_gap_left = minf(_music_gap_left, _gap)
	var amb: Vector2 = AudioMix.ambience_for(snap)
	_ambience_target[0] = amb.x
	_ambience_target[1] = amb.y
	_ambience_target[2] = amb.y * AudioCues.AMBIENCE_CALLS_SCALE
	_hum_target = AudioMix.finale_hum_level(snap)
	if _hum != null:
		_hum.pitch_scale = AudioMix.finale_hum_pitch(snap.finale_heat)
	_candidates = candidates


## Überblendungen und Ausschnitte um [param dt] s weiterführen.
func advance(dt: float) -> void:
	if _shut_down or not _attached:
		return
	_advance_music(dt)
	for i: int in _ambience.size():
		_ambience_gain[i] = AudioMix.approach(
			_ambience_gain[i], _ambience_target[i], AMBIENCE_FADE_RATE * _fade_rate_scale, dt
		)
		_drive_loop(_ambience[i], _ambience_gain[i])
	_hum_gain = AudioMix.approach(_hum_gain, _hum_target, AMBIENCE_FADE_RATE * 2.0, dt)
	_drive_loop(_hum, _hum_gain, AudioCues.FINALE_HUM_DB)
	_rain_gain = AudioMix.approach(_rain_gain, _rain_target, AMBIENCE_FADE_RATE * 2.0, dt)
	_drive_loop(_rain, _rain_gain, AudioCues.RAIN_DB)
	_advance_engine(dt)
	_advance_clips()


func _advance_music(dt: float) -> void:
	for i: int in 2:
		_music_gain[i] = AudioMix.approach(
			_music_gain[i], _music_target[i], MUSIC_FADE_RATE * _fade_rate_scale, dt
		)
		var p: AudioStreamPlayer = _music[i]
		if p.playing:
			p.volume_db = AudioMix.gain_to_db(_music_gain[i])
			if _music_gain[i] <= AudioMix.SILENCE_GAIN and _music_target[i] <= 0.0:
				p.stop()
	var active: AudioStreamPlayer = _music[_music_active]
	if active.playing or _candidates.is_empty():
		return
	# Das Stück ist zu Ende: Pause, dann das nächste aus der Auswahl.
	if not _music_waiting:
		_music_waiting = true
		_music_gap_left = _gap
		_music_ids[_music_active] = ""
		return
	_music_gap_left -= dt
	if _music_gap_left <= 0.0:
		_start_track(MusicPlan.pick_next(_candidates, _music_last, _rng.randf()))


## Überblendet auf Stück [param id] (der andere Player blendet aus).
func _start_track(id: String) -> void:
	if id == "" or not MusicPlan.TRACKS.has(id):
		return
	var old: int = _music_active
	_music_target[old] = 0.0
	_music_active = 1 - old
	var p: AudioStreamPlayer = _music[_music_active]
	p.stream = _stream(MusicPlan.TRACKS[id])
	_music_gain[_music_active] = 0.0
	_music_target[_music_active] = _level
	_music_ids[_music_active] = id
	_music_last = id
	_music_gap_left = 0.0
	_music_waiting = false
	p.volume_db = AudioMix.SILENCE_DB
	p.play()


## Motorton des eigenen Fahrzeugs: [param kind] aus [constant AudioCues.ENGINES] ("" = aus),
## [param gas] = Gaspedal bzw. Leistung 0..1, [param speed_frac] = Tempo-Anteil (negativ: wie
## [param gas]), [param speed] = Tempo (m/s), [param on_ground] = Bodenkontakt. Wechselt der
## Antrieb, blendet der alte aus und der neue ein.
func set_engine(
	kind: String, gas: float, speed_frac: float = -1.0, speed: float = 0.0, on_ground: bool = true
) -> void:
	if _shut_down or _engine == null:
		return
	var k: String = kind if AudioCues.ENGINES.has(kind) else ""
	if k != _engine_kind:
		_engine_kind = k
		_engine_state.reset(k)
		if k != "":
			_set_layer_stream(_engine, AudioCues.engine_layer(k, "idle"))
			_set_layer_stream(_engine_load, AudioCues.engine_layer(k, "load"))
			_engine_gain[0] = 0.0
			_engine_gain[1] = 0.0
	_engine_gas = clampf(gas, 0.0, 1.0)
	_engine_speed_frac = clampf(speed_frac if speed_frac >= 0.0 else gas, 0.0, 1.0)
	_engine_speed = maxf(speed, 0.0)
	_engine_ground = on_ground


func _set_layer_stream(p: AudioStreamPlayer, layer: Dictionary) -> void:
	p.stop()
	p.stream = _loop_stream(str(layer["path"])) if not layer.is_empty() else null


## Hupe (Taste H im Fahrzeug; [FleetControl] prüft, ob der Spieler sitzt).
func horn() -> void:
	play(AudioCues.HORN)


## Zustand des Motortons (Tests): Drehzahl, Gang, Pegel der Schichten.
func engine_state() -> EngineSound:
	return _engine_state


## Aktuelle Pegel (linear) der Schichten Leerlauf, Last, Reifen, Wind (Tests).
func engine_gains() -> PackedFloat32Array:
	return _engine_gain.duplicate()


## Crew-Schleifen (M5.5 Teil 4): an [param positions] (lokal) die Arten [param kinds] aus
## [constant AudioCues.CREW_LOOPS] ("saw", "buzz", "motor", "drone"); höchstens
## [constant CREW_LOOPS], die übrigen verstummen.
func set_crew_loops(positions: Array[Vector3], kinds: PackedStringArray) -> void:
	if _shut_down or not _attached or _crew.is_empty():
		return
	for i: int in _crew.size():
		var p: AudioStreamPlayer3D = _crew[i]
		var kind: String = kinds[i] if i < kinds.size() and i < positions.size() else ""
		if not AudioCues.CREW_LOOPS.has(kind):
			kind = ""
		if kind != _crew_kinds[i]:
			p.stop()
			_crew_kinds[i] = kind
			if kind != "":
				var info: Dictionary = AudioCues.CREW_LOOPS[kind]
				p.stream = _loop_stream(info["path"] as String)
				p.volume_db = info["db"] as float
				p.play(_rng.randf() * maxf(p.stream.get_length() - 1.0, 0.0))
		if kind != "":
			p.global_position = positions[i]


## Aktive Crew-Schleifen (Arten), für Tests.
func crew_loop_kinds() -> PackedStringArray:
	return _crew_kinds.duplicate()


## Aktueller Antrieb des Motortons ("" = aus), für Tests.
func engine_kind() -> String:
	return _engine_kind


func _advance_engine(dt: float) -> void:
	if _engine == null:
		return
	var es: EngineSound = _engine_state
	es.step(_engine_gas, _engine_speed_frac, _engine_speed, _engine_ground, dt)
	var targets: PackedFloat32Array = [
		es.idle_gain(), es.load_gain(), es.tire_gain(), es.wind_gain()
	]
	for i: int in 4:
		_engine_gain[i] = AudioMix.approach(_engine_gain[i], targets[i], ENGINE_FADE_RATE, dt)
	var idle: Dictionary = AudioCues.engine_layer(_engine_kind, "idle")
	var load_layer: Dictionary = AudioCues.engine_layer(_engine_kind, "load")
	_engine.pitch_scale = es.pitch()
	_engine_load.pitch_scale = es.pitch()
	_drive_loop(_engine, _engine_gain[0], idle.get("db", 0.0) as float)
	_drive_loop(_engine_load, _engine_gain[1], load_layer.get("db", 0.0) as float)
	_tires.pitch_scale = 0.8 + 0.5 * es.speed_frac
	_drive_loop(_tires, _engine_gain[2], AudioCues.TIRE_LOOP["db"] as float)
	_drive_loop(_wind, _engine_gain[3], AudioCues.WIND_LOOP["db"] as float)


func _drive_loop(p: AudioStreamPlayer, gain: float, base_db: float = 0.0) -> void:
	if p == null or p.stream == null:
		return
	if gain <= AudioMix.SILENCE_GAIN:
		if p.playing:
			p.stop()
		return
	p.volume_db = base_db + AudioMix.gain_to_db(gain)
	if not p.playing:
		p.play(_rng.randf() * maxf(p.stream.get_length() - 1.0, 0.0))


func _advance_clips() -> void:
	if _stop_at.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	for p: Node in _stop_at.keys():
		var end: int = _stop_at[p]
		var left: float = float(end - now) / 1000.0
		if left <= 0.0:
			_stop_voice(p)
			_stop_at.erase(p)
		elif left < CLIP_FADE_S:
			_lower_voice(p, 6.0)


func _stop_voice(p: Node) -> void:
	if p is AudioStreamPlayer:
		(p as AudioStreamPlayer).stop()
	elif p is AudioStreamPlayer3D:
		(p as AudioStreamPlayer3D).stop()


func _lower_voice(p: Node, db: float) -> void:
	if p is AudioStreamPlayer:
		(p as AudioStreamPlayer).volume_db -= db
	elif p is AudioStreamPlayer3D:
		(p as AudioStreamPlayer3D).volume_db -= db


# --- Abfragen (Tests, Smoke-Test) -------------------------------------------------------


## Aktuelle Musik-Lage.
func music_context() -> MusicPlan.Context:
	return _context


## ID des Stücks, das gerade führt ("" = keins).
func music_track() -> String:
	return _music_ids[_music_active]


## Zielpegel der Musik (linear) und des führenden Players.
func music_target() -> float:
	return _music_target[_music_active]


## Zielpegel des Ambientes: x = Grund, y = Vögel.
func ambience_target() -> Vector2:
	return Vector2(_ambience_target[0], _ambience_target[1])


## Zielpegel des Finale-Brummens.
func hum_target() -> float:
	return _hum_target


## true, wenn Musik, Ambiente und Brummen ausgeblendet sind bzw. werden (Endsequenz).
func is_silencing() -> bool:
	return (
		_music_target[0] <= 0.0
		and _music_target[1] <= 0.0
		and ambience_target() == Vector2.ZERO
		and _hum_target <= 0.0
	)


## Sofort auf die Zielpegel springen (Tests, Screenshots).
func settle() -> void:
	for i: int in 2:
		_music_gain[i] = _music_target[i]
	for i: int in _ambience.size():
		_ambience_gain[i] = _ambience_target[i]
	_hum_gain = _hum_target
	advance(0.0)


func _build_players() -> void:
	for i: int in VOICES_2D:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "Sfx%d" % i
		p.bus = AudioMix.BUS_SFX
		add_child(p)
		_voices_2d.append(p)
	for i: int in VOICES_3D:
		var p3: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3.name = "Sfx3D%d" % i
		p3.bus = AudioMix.BUS_SFX
		p3.unit_size = UNIT_SIZE_3D
		p3.max_distance = MAX_DISTANCE_3D
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_voices_3d.append(p3)
	for i: int in 2:
		var m: AudioStreamPlayer = AudioStreamPlayer.new()
		m.name = "Music%d" % i
		m.bus = AudioMix.BUS_MUSIC
		add_child(m)
		_music.append(m)
	var amb_paths: PackedStringArray = [
		AudioCues.AMBIENCE_BED, AudioCues.AMBIENCE_BIRDS, AudioCues.AMBIENCE_CALLS
	]
	for i: int in amb_paths.size():
		var a: AudioStreamPlayer = AudioStreamPlayer.new()
		a.name = "Ambience%d" % i
		a.bus = AudioMix.BUS_AMBIENCE
		a.stream = _loop_stream(amb_paths[i])
		add_child(a)
		_ambience.append(a)
	_rain = AudioStreamPlayer.new()
	_rain.name = "Rain"
	_rain.bus = AudioMix.BUS_AMBIENCE
	_rain.stream = _loop_stream(AudioCues.RAIN_LOOP)
	add_child(_rain)
	_hum = AudioStreamPlayer.new()
	_hum.name = "FinaleHum"
	_hum.bus = AudioMix.BUS_SFX
	_hum.stream = _loop_stream(AudioCues.FINALE_HUM)
	add_child(_hum)
	for i: int in CREW_LOOPS:
		var c: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		c.name = "Crew3D%d" % i
		c.bus = AudioMix.BUS_SFX
		c.unit_size = UNIT_SIZE_3D
		c.max_distance = 160.0
		c.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(c)
		_crew.append(c)
	_engine = _engine_player("Engine")
	_engine_load = _engine_player("EngineLoad")
	_tires = _engine_player("Tires", AudioCues.TIRE_LOOP["path"] as String)
	_wind = _engine_player("Wind", AudioCues.WIND_LOOP["path"] as String)


func _engine_player(node_name: String, path: String = "") -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.name = node_name
	p.bus = AudioMix.BUS_SFX
	if path != "":
		p.stream = _loop_stream(path)
	add_child(p)
	return p

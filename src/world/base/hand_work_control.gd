class_name HandWorkControl
extends Node
## Handarbeit an einer Station der Basis (Paket B10, `docs/PLAN_BASIS.md` 2.3): E an der Station
## startet Läufe des Hand-Minigames ([Minigame], Overlay [MinigameOverlay] neben dem Fadenkreuz,
## die Welt bleibt sichtbar). Jeder gelungene Lauf geht als Befehl `hand_work` an den Kern, sobald
## dessen Mindestdauer um ist; ein Fehlschlag kostet nur Zeit. Der Kern führt Perfekt-Tempo und
## Akkord-Bonus ([HandStations]); hier werden sie angezeigt und mit Ton begleitet. Es gibt keine
## Einstellung „automatisch“ (Entscheidung 7.7): ohne Klick wird nie ein Gang daraus. Laufen
## oder E beenden die Arbeit; leere Zutaten, volle Trage oder Erschöpfung ebenso (mit Meldung).

signal notice(key: String)
signal started(station: String)
signal stopped(station: String)
## Ein Gang wurde vom Kern angenommen ([param perfect]: Perfekt-Treffer).
signal gang_done(station: String, perfect: bool)

## Pause (s) nach einem Fehlschlag, bevor der nächste Lauf beginnt.
const RETRY_S: float = 0.45
## Töne je Minigame-Typ (Treffer) und Tonhöhe je Serienschritt.
const HIT_CUES: Dictionary[String, String] = {
	Minigame.TAKT: AudioCues.SAW_HIT,
	Minigame.RING: AudioCues.TABLET_TAP,
	Minigame.KREISEN: AudioCues.LOG_KNOCK,
	Minigame.HALTEN: AudioCues.TABLET_TAP,
	Minigame.HAEMMERN: AudioCues.AXE_HIT,
}
const PITCH_STEP: float = 0.045
## Ablehnungsgrund des Kerns -> Meldung.
const REASON_KEYS: Dictionary[String, String] = {
	HandStations.NO_INPUT: "HAND_NOTICE_NO_INPUT",
	HandStations.CARRY_FULL: "HAND_NOTICE_CARRY_FULL",
	HandStations.EXHAUSTED: "HAND_NOTICE_EXHAUSTED",
}

var station: String = ""
var game: Minigame = null
var overlay: MinigameOverlay = null
## true: die Läufe stehen still (Screenshots).
var paused: bool = false

var _view: HandStationsView = null
var _report: Callable = Callable()
var _layer: CanvasLayer = null
var _pending: int = -2
var _retry: float = 0.0
var _streak: int = 0


func setup(p_view: HandStationsView, p_report: Callable) -> void:
	name = "HandWorkControl"
	_view = p_view
	_report = p_report


func using() -> bool:
	return station != ""


## Arbeit an [param id] beginnen. false, wenn nichts zu tun ist (mit Meldung).
func start(id: String) -> bool:
	if using() or not GameManager.is_running():
		return false
	var s: GameSession = GameManager.session
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(id)
	var me: PlayerState = s.state.player(GameManager.local_player())
	if sd == null or me == null or not HandStations.is_owned(s.state, id):
		return false
	if HandStations.is_automated(s.state, id):
		return false
	_call_report()
	if me.exhausted:
		notice.emit("HAND_NOTICE_EXHAUSTED")
		return false
	if not HandStations.near(s.defs, HandStations.record(s.state, id), sd, me):
		notice.emit("HAND_NOTICE_TOO_FAR")
		return false
	station = id
	_make_overlay(s, sd)
	_begin_run()
	started.emit(id)
	return true


## Arbeit beenden.
func stop(with_notice_key: String = "") -> void:
	if not using():
		return
	var id: String = station
	station = ""
	game = null
	_pending = -2
	if _layer != null:
		_layer.queue_free()
		_layer = null
		overlay = null
	if with_notice_key != "":
		notice.emit(with_notice_key)
	stopped.emit(id)


func _make_overlay(s: GameSession, sd: DefsHandStations.StationDef) -> void:
	_layer = CanvasLayer.new()
	_layer.name = "HandWorkLayer"
	_layer.layer = 6
	add_child(_layer)
	overlay = MinigameOverlay.new()
	overlay.title = tr(sd.name_key)
	overlay.streak_len = s.defs.base.hand.hand.streak_len
	_layer.add_child(overlay)
	overlay.visible = true


func _call_report() -> void:
	if _report.is_valid():
		_report.call()


## Neuer Lauf nach dem Stand von Charakter und Bonus-Tempo der Station.
func _begin_run() -> void:
	var s: GameSession = GameManager.session
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(station)
	var me: PlayerState = s.state.player(GameManager.local_player())
	var rec: Dictionary = HandStations.record(s.state, station)
	if sd == null or me == null or rec.is_empty():
		stop()
		return
	_streak = GameState._int(rec, "streak", 0)
	game = Minigame.for_station(s.defs, s.state, me, sd, rec, randi())
	game.graded.connect(_on_graded)
	game.finished.connect(_on_finished)
	_pending = -2
	if overlay != null:
		overlay.game = game
		overlay.streak = _streak


func _on_graded(grade: int, _at: float) -> void:
	if overlay != null:
		overlay.show_grade(grade)
	var up: float = 1.0 + PITCH_STEP * minf(float(_streak), 12.0)
	if grade == Minigame.GRADE_MISS:
		_sound(AudioCues.UI_CLICK, 0.7)
		return
	var cue: String = HIT_CUES.get(game.kind, AudioCues.SAW_HIT)
	_sound(cue, up)
	if grade == Minigame.GRADE_PERFECT:
		_sound(AudioCues.COIN, up)


func _on_finished(result: int) -> void:
	if result == Minigame.RESULT_MISS:
		_retry = RETRY_S
		_pending = -2
		return
	_pending = game.command_grade()


## Gang an den Kern geben, sobald die Mindestdauer um ist.
func _submit() -> void:
	var s: GameSession = GameManager.session
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(station)
	var me: PlayerState = s.state.player(GameManager.local_player())
	if sd == null or me == null:
		stop()
		return
	if HandStations.ticks_until_ready(s.defs, s.state, me, station) > 0:
		return
	_call_report()
	var rec: Dictionary = HandStations.record(s.state, station)
	var start_idx: int = GameState._int(rec, "rcp", 0)
	var tries: int = maxi(sd.recipes.size(), 1)
	var r: CommandResult = null
	for k: int in tries:
		var recipe: String = ""
		if not sd.recipes.is_empty():
			recipe = sd.recipes[(start_idx + k) % sd.recipes.size()]
		r = GameManager.submit(GameCommand.hand_work(station, _pending, recipe))
		if r.ok or r.reason != HandStations.NO_INPUT:
			break
	if r.ok:
		_after_gang(r)
		return
	match r.reason:
		HandStations.TOO_FAST:
			return
		HandStations.NO_INPUT, HandStations.CARRY_FULL, HandStations.EXHAUSTED:
			stop(REASON_KEYS[r.reason])
		_:
			stop("HAND_NOTICE_TOO_FAR")


func _after_gang(r: CommandResult) -> void:
	var perfect: bool = _pending == 1
	if perfect:
		_sound(AudioCues.RESOLVED, 1.0 + PITCH_STEP * minf(float(_streak), 12.0))
	var id: String = station
	var n: HandStationNode = _view.nodes.get(id) if _view != null else null
	if n != null:
		n.work_pulse(perfect)
	gang_done.emit(id, perfect)
	if r.data.get("exhausted_now", false):
		stop("HAND_NOTICE_EXHAUSTED")
		return
	_begin_run()


## Klick bzw. Leertaste (Druck) und Loslassen.
func press() -> void:
	if using() and game != null and not paused:
		game.press()


func release() -> void:
	if using() and game != null and not paused:
		game.release()


## Zeit der Läufe um [param dt] weiter (auch für Tests und Screenshots).
func step(dt: float) -> void:
	if not using() or game == null:
		return
	if _pending > -2:
		_submit()
		return
	if _retry > 0.0:
		_retry -= dt
		if _retry <= 0.0:
			_begin_run()
		return
	game.advance(dt)
	if overlay != null and game.done:
		overlay.streak = _streak


func _sound(cue: String, pitch: float) -> void:
	if GameManager.is_running():
		AudioManager.play(cue, null, pitch)


func _unhandled_input(event: InputEvent) -> void:
	if not using():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				press()
			else:
				release()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var k: InputEventKey = event
		if k.keycode == KEY_SPACE and not k.echo:
			if k.pressed:
				press()
			else:
				release()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not using():
		return
	if not GameManager.is_running():
		stop()
		return
	if not paused:
		step(delta)
	if Input.get_vector("move_left", "move_right", "move_back", "move_forward") != Vector2.ZERO:
		stop()

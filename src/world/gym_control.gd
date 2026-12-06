class_name GymControl
extends Node
## Training an den Gym-Geräten (M5.10 Teil B4; seit 2026-12-05 mit Minigames statt Warte-Training,
## `docs/PLAN.md` Änderungslog): E am Gerät schickt den Befehl `gym` ([GameCommand.gym]); bei Erfolg
## steht der Spieler am `use_spot`, die Kamera `camera_use` des Geräts zeigt ihn von außen
## ([GymFigure] mit dem Outfit des Konzern-Titels), das Gerät läuft mit seiner Action. Dann folgen
## Runden eines Minigames ([GymGame], Anzeige [GymGameView]): bereit, spielen, Ergebnis mit Stempel;
## nach jeder Runde geht ihre Treffer-Liste als Befehl `gym_result` an den Core, der XP vergibt.
## Unbegrenzt viele Runden, keine SP-Kosten. E oder Laufen beendet die Einheit (Befehl `gym` mit
## `on = false`). Die Regeln (Wertung, XP, Abo, Belegung) liegen im Core ([GymTraining],
## [Character]); diese Klasse führt die Runde und zeigt sie.
##
## Seit Paket B9 steht die Gym-Ecke in der Basis ([GymStation]): die Klasse kennt keine Welt mehr,
## nur Bühne (Elternknoten der Übungskamera), Spielerfigur ([PlayerRig]), Halle ([GymHall]) und
## die Meldung der Körperlage an den Kern.

## Kurze Meldung ohne Taste (Übersetzungs-Key), z. B. „Ohne Gym-Abo …“.
signal notice(key: String)
## Einheit hat begonnen bzw. geendet (Gerät-ID aus `balance.json`).
signal started(device: String)
signal stopped(device: String)
## Treffer in der laufenden Runde (Güte, Serie, Ort in Spielkoordinaten), Runde begonnen (Nummer),
## Runde zu Ende (Ergebnis steht in [member result]).
signal popped(grade: int, combo: int, at: Vector2)
signal round_started(number: int)
signal round_finished

## Phasen einer Runde: Bereit-Anzeige, Spiel, Ergebnis mit Stempel.
const PHASE_READY: int = 0
const PHASE_PLAY: int = 1
const PHASE_RESULT: int = 2
## Dauer der Bereit-Anzeige (s) und Sperre der Ergebnis-Anzeige gegen Doppelklicks (s).
const READY_S: float = 1.2
const RESULT_LOCK_S: float = 1.1
## Zeitpunkt (s nach Rundenende), an dem der Stempel aufschlägt.
const STAMP_AT_S: float = 0.63

## Sichtfeld der Übungskamera (Grad) und Nah-/Fernebene.
const CAMERA_FOV: float = 70.0
## Blickziel der Übungskamera über dem Fußpunkt je Gerät (m): die Figur gehört ganz ins Bild.
const LOOK_HEIGHT: Dictionary[String, float] = {
	"gym_bench_press": 0.75,
	"gym_dumbbell_rack": 1.0,
	"gym_treadmill": 1.15,
	"gym_pullup_bar": 1.55,
	"gym_punching_bag": 1.2,
	"gym_chop_stump": 1.0,
}
## Ablehnungsgrund des Befehls -> Meldung.
const REASON_KEYS: Dictionary[String, String] = {
	Character.NO_PASS: "GYM_NOTICE_NO_PASS",
	Character.DEVICE_BUSY: "GYM_NOTICE_BUSY",
}

## Gerät in Benutzung (ID aus `balance.json`, "" = keins) und Sekunden seit dem Start.
var device: String = ""
var elapsed: float = 0.0
## Minigame: laufende Runde, Phase und Zeit darin, Nummer der Runde, Ergebnis der letzten Runde
## (`rating`, `tier`, `stamp_key`, `gain`, `hits`, `perfects`, `combo`, `round`).
var game: GymGame = null
var phase: int = PHASE_READY
var phase_t: float = 0.0
var round_no: int = 0
var result: Dictionary = {}
## true: die Runde steht still (Screenshots).
var paused: bool = false
## Stand vor der Übung: der Spieler kehrt dorthin zurück.
var figure: GymFigure = null

## Letzte Richtungstaste ([constant GymGame.DIR_LEFT] …, −1 keine) und ihre Zeit ([member elapsed]).
var last_dir: int = -1
var last_dir_t: float = -10.0

var _stage: Node3D = null
var _rig: PlayerRig = null
var _hall: GymHall = null
var _report: Callable = Callable()
var _camera: Camera3D = null
var _model: String = ""
var _stand: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _view: GymGameView = null
var _layer: CanvasLayer = null
var _shake: float = 0.0
var _anim_t: float = 0.0
var _stamped: bool = false


## [param p_stage]: Elternknoten der Übungskamera, [param p_rig]: Spielfigur, [param p_hall]: die
## Geräte, [param p_report]: meldet die Körperlage an den Kern (vor dem Befehl `gym`).
func setup(p_stage: Node3D, p_rig: PlayerRig, p_hall: GymHall, p_report: Callable) -> void:
	name = "GymControl"
	_stage = p_stage
	_rig = p_rig
	_hall = p_hall
	_report = p_report


## Die Halle (null, solange das Modell fehlt).
func hall() -> GymHall:
	return _hall


func using() -> bool:
	return device != ""


## Kandidaten auf dem Blickstrahl: Gym-Gerät, Getränkeautomat, Aschenbecher (nur der nächste).
func target_at(from: Vector3, dir: Vector3) -> Interaction.Target:
	var h: GymHall = hall()
	if h == null or using():
		return null
	var deco: Array = h.pick_deco(from, dir, Interaction.REACH_INFO)
	var hit: Array = h.pick(from, dir, Interaction.REACH_GYM)
	if not deco.is_empty() and (hit.is_empty() or (deco[1] as float) < (hit[1] as float)):
		var keys: Array = GymLayout.DECO_KEYS[str(deco[0])]
		var info: Interaction.Target = Interaction.Target.of(
			Interaction.Kind.MACHINE, deco[1] as float
		)
		info.id = str(deco[0])
		info.name_key = str(keys[0])
		info.status_key = str(keys[1])
		return info
	if hit.is_empty():
		return null
	var id: String = device_of_model(hit[0] as String)
	if id == "":
		return null
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.GYM_DEVICE, hit[1] as float)
	t.id = id
	return t


## Gerät-ID aus `balance.json` zum Modellnamen (`gym_bench_press` -> `bench`), "" ohne.
func device_of_model(model: String) -> String:
	if not GameManager.is_running():
		return ""
	for g: DefsProgress.GymDef in GameManager.session.defs.progress.gym:
		if g.model.get_file().get_basename() == model:
			return g.id
	return ""


## Einheit am Gerät [param id] beginnen. false (mit Meldung), wenn der Core ablehnt.
func start(id: String) -> bool:
	var h: GymHall = hall()
	if h == null or using() or not GameManager.is_running():
		return false
	var g: DefsProgress.GymDef = GameManager.session.defs.progress.gym_device(id)
	if g == null:
		return false
	var key: String = g.model.get_file().get_basename()
	var pose: Dictionary = h.use_pose(key)
	if pose.is_empty():
		return false
	_report_body()
	var r: CommandResult = GameManager.submit(GameCommand.gym(id, true))
	if not r.ok:
		notice.emit(REASON_KEYS.get(r.reason, "GYM_NOTICE_TIRED"))
		return false
	device = id
	_model = key
	elapsed = 0.0
	_stand = pose["stand"]
	_yaw = pose["yaw"]
	var rig: PlayerRig = _rig
	rig.station_lock = true
	rig.place(_stand, _yaw)
	_make_camera(pose, key)
	# Gerät zuerst: die Figur greift beim Aufbau schon nach den bewegten Griffen.
	h.set_running(key, true)
	_make_figure(h, key)
	_make_view()
	round_no = 0
	_anim_t = 0.0
	begin_round()
	started.emit(id)
	return true


## Einheit beenden: Befehl `gym` aus, Ego-Kamera zurück, Spieler steht am Gerät.
func stop(with_notice: bool = false) -> void:
	if not using():
		return
	var id: String = device
	var key: String = _model
	device = ""
	_model = ""
	if GameManager.is_running():
		var me: PlayerState = GameManager.session.state.player(GameManager.local_player())
		if me != null and me.gym != "":
			GameManager.submit(GameCommand.gym(id, false))
	var h: GymHall = hall()
	if h != null:
		h.set_running(key, false)
	if figure != null:
		figure.queue_free()
		figure = null
	if _layer != null:
		_layer.queue_free()
		_layer = null
		_view = null
	game = null
	if _camera != null:
		_camera.queue_free()
		_camera = null
	var rig: PlayerRig = _rig
	rig.station_lock = false
	rig.place(_stand, _yaw)
	rig.camera().visible = true
	rig.camera().make_current()
	_report_body()
	if with_notice:
		notice.emit("GYM_NOTICE_DONE")
	stopped.emit(id)


## Übungskamera (`camera_use`) und Spielfigur aufbauen.
func _make_camera(pose: Dictionary, key: String) -> void:
	_camera = Camera3D.new()
	_camera.name = "GymCamera"
	_camera.fov = CAMERA_FOV
	_camera.near = 0.05
	_camera.far = 600.0
	_stage.add_child(_camera)
	var at: Vector3 = pose["camera"]
	var spot: Vector3 = pose["spot"]
	var height: float = LOOK_HEIGHT.get(key, 1.0)
	var aim: Vector3 = spot + Vector3(0.0, height, 0.0)
	_camera.global_position = at
	_camera.look_at(aim, Vector3.UP)
	_camera.make_current()
	# Die Ego-Kamera samt Werkzeug in der Hand bleibt für die Übungskamera unsichtbar.
	_rig.camera().visible = false


func _report_body() -> void:
	if _report.is_valid():
		_report.call()


func _make_figure(h: GymHall, key: String) -> void:
	figure = GymFigure.new()
	h.add_child(figure)
	var outfit: int = 0
	var s: GameSession = GameManager.session
	if s.defs.progress.enabled:
		outfit = clampi(Company.rank(s.defs, s.state), 0, VehicleModels.OUTFITS.size() - 1)
	figure.setup(h, key, outfit)


## Übungskamera (Tests, Screenshots).
func camera() -> Camera3D:
	return _camera


## Anzeige des Minigames (null außerhalb der Übung).
func view() -> GymGameView:
	return _view


## Konstanten der Minigames aus `balance.json`.
func def() -> GymGameDef:
	return GameManager.session.defs.progress.gym_game


func _make_view() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "GymGameLayer"
	_layer.layer = 6
	add_child(_layer)
	_view = GymGameView.new()
	_layer.add_child(_view)
	_view.setup(self)


# --- Runden -------------------------------------------------------------------------------


## Neue Runde am Gerät (Bereit-Anzeige, dann Spiel).
func begin_round() -> void:
	var g: DefsProgress.GymDef = GameManager.session.defs.progress.gym_device(device)
	if g == null:
		return
	round_no += 1
	game = GymGame.create(g.game, def(), randi())
	game.graded.connect(_on_graded)
	game.finished.connect(_on_finished)
	phase = PHASE_READY
	phase_t = 0.0
	result = {}
	_stamped = false
	var panel: GymPanel = _panel()
	if panel != null:
		panel.round_no = round_no
	round_started.emit(round_no)


## Sekunden bis zum Start der Runde (0 danach).
func ready_left() -> float:
	return maxf(READY_S - phase_t, 0.0) if phase == PHASE_READY else 0.0


## true, sobald die Ergebnis-Anzeige Eingaben für die nächste Runde annimmt.
func result_ready() -> bool:
	return phase == PHASE_RESULT and phase_t >= RESULT_LOCK_S


## Klick der Anzeige: [param field] ist der Ort im Zielfeld (Einheitskreis), beim Timing egal.
## Bei Halten, Rhythmus, Kombos und Kreisen wirkt der Klick im Spiel nicht (Maus: [method hold],
## [method pointer_at]); nach der Runde startet er die nächste.
func click_at(field: Vector2) -> void:
	match phase:
		PHASE_PLAY:
			if game is GymTargetsGame:
				(game as GymTargetsGame).click(field)
			elif game is GymTimingGame:
				(game as GymTimingGame).press()
		PHASE_RESULT:
			if result_ready():
				begin_round()


## Leertaste bzw. Enter: Zeiger anhalten bzw. nächste Runde.
func press_action() -> void:
	if phase == PHASE_PLAY and game is GymTimingGame:
		(game as GymTimingGame).press()
	elif phase == PHASE_RESULT and result_ready():
		begin_round()


## Richtungstaste ([constant GymGame.DIR_LEFT] …) im Spiel; merkt sich die Taste für die Anzeige.
func key_dir(dir: int) -> void:
	if phase != PHASE_PLAY or game == null:
		return
	last_dir = dir
	last_dir_t = elapsed
	game.press_dir(dir)


## Mausort im Feld des Spiels (Einheiten je Spiel, siehe [GymGameView]).
func pointer_at(field: Vector2) -> void:
	if phase == PHASE_PLAY and game != null:
		game.pointer(field)


## Halte-Taste (Leertaste, linke Maustaste) gedrückt bzw. losgelassen.
func hold(on: bool) -> void:
	if game != null:
		game.set_hold(on and phase == PHASE_PLAY)


## Einheit abbrechen (Esc): wie E, mit der Meldung „Einheit beendet“.
func abort() -> void:
	stop(true)


## Zeit der Runde um [param dt] weiter (auch für Tests und Screenshots).
func step(dt: float) -> void:
	phase_t += dt
	match phase:
		PHASE_READY:
			if phase_t >= READY_S:
				phase = PHASE_PLAY
				phase_t = 0.0
		PHASE_PLAY:
			if game != null:
				game.advance(dt)
		PHASE_RESULT:
			if not _stamped and phase_t >= STAMP_AT_S:
				_stamped = true
				_shake = 1.0
				_sound(AudioCues.RESOLVED, 1.0)


func _on_graded(grade: int, combo: int, at: Vector2) -> void:
	popped.emit(grade, combo, at)
	var up: float = 1.0 + 0.045 * minf(float(combo), 14.0)
	var hit_cue: String = AudioCues.TABLET_TAP
	if game is GymTargetsGame or game is GymComboGame:
		hit_cue = AudioCues.AXE_HIT
	match grade:
		GymTraining.GRADE_PERFECT:
			_sound(hit_cue, up)
			_sound(AudioCues.COIN, up)
			_shake = 0.7
		GymTraining.GRADE_HIT:
			_sound(hit_cue, up)
			_shake = 0.4
		_:
			_sound(AudioCues.UI_CLICK, 0.7)
			_shake = 0.15
	if figure != null:
		figure.kick(0.5 if grade == GymTraining.GRADE_MISS else 1.0)


func _on_finished() -> void:
	var s: GameSession = GameManager.session
	var g: DefsProgress.GymDef = s.defs.progress.gym_device(device)
	var me: PlayerState = s.state.player(GameManager.local_player())
	if g == null or me == null or game == null:
		return
	var gg: GymGameDef = def()
	var rate: float = GymTraining.rating_for(gg, g, game.grades)
	var gain: PackedFloat64Array = GymTraining.round_gain(
		s.defs, g, me, Character.mods(s.defs, s.state, me), rate
	)
	var r: CommandResult = GameManager.submit(GameCommand.gym_result(device, game.grades))
	if not r.ok:
		gain = PackedFloat64Array([0.0, 0.0, 0.0])
	var tier: int = GymTraining.tier(gg, rate)
	var variant: int = (round_no + game.hits) % 2
	result = {
		"rating": rate,
		"tier": tier,
		"stamp_key": "GYM_RATE_%d_%d" % [tier, variant],
		"gain": gain,
		"hits": game.hits,
		"perfects": game.perfects,
		"combo": game.best_combo,
		"round": round_no,
	}
	phase = PHASE_RESULT
	phase_t = 0.0
	round_finished.emit()


func _sound(cue: String, pitch: float) -> void:
	if GameManager.is_running():
		AudioManager.play(cue, null, pitch)


func _panel() -> GymPanel:
	return get_tree().root.find_child("GymPanel", true, false) as GymPanel


## Richtungstaste zum Tastencode: A/Links, D/Rechts, W/Hoch, S/Runter; sonst −1.
static func dir_of_key(k: InputEventKey) -> int:
	var code: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	match code:
		KEY_A, KEY_LEFT:
			return GymGame.DIR_LEFT
		KEY_D, KEY_RIGHT:
			return GymGame.DIR_RIGHT
		KEY_W, KEY_UP:
			return GymGame.DIR_UP
		KEY_S, KEY_DOWN:
			return GymGame.DIR_DOWN
	return -1


## Esc bricht die Einheit ab (vor dem Pausemenü, das Esc sonst nähme).
func _input(event: InputEvent) -> void:
	if not using() or not event.is_action_pressed("toggle_menu"):
		return
	abort()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not using() or not event is InputEventKey:
		return
	var k: InputEventKey = event
	if game != null and game.uses_keys():
		var d: int = dir_of_key(k)
		if d >= 0:
			if k.pressed and not k.echo:
				key_dir(d)
			get_viewport().set_input_as_handled()
			return
	var is_action: bool = k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
	if not is_action:
		return
	if game is GymHoldGame and phase == PHASE_PLAY:
		hold(k.pressed)
		get_viewport().set_input_as_handled()
	elif k.pressed and not k.echo:
		press_action()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not using():
		return
	elapsed += delta
	if not GameManager.is_running():
		stop()
		return
	var me: PlayerState = GameManager.session.state.player(GameManager.local_player())
	if me == null or me.gym != device:
		# Der Core hat die Einheit beendet (Fahrzeug, neue Partie).
		stop(true)
		return
	if not paused:
		step(delta)
	var pace: float = 1.0
	if game != null:
		pace += 0.06 * minf(float(game.combo), 10.0)
	_anim_t += delta * pace
	if figure != null:
		figure.advance(delta, _anim_t)
	_shake = maxf(_shake - delta * 4.0, 0.0)
	if _camera != null:
		var a: float = 0.012 * _shake
		_camera.h_offset = randf_range(-a, a)
		_camera.v_offset = randf_range(-a, a)
	var keys_game: bool = game != null and game.uses_keys()
	if (
		not keys_game
		and Input.get_vector("move_left", "move_right", "move_back", "move_forward") != Vector2.ZERO
	):
		stop(true)

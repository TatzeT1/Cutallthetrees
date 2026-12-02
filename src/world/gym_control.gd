class_name GymControl
extends Node
## Training an den Gym-Geräten (M5.10 Teil B4, `docs/FORTSCHRITT.md` 3.3): E am Gerät schickt den
## Befehl `gym` ([GameCommand.gym]); bei Erfolg steht der Spieler am `use_spot`, die Kamera
## `camera_use` des Geräts zeigt ihn von außen bei der Übung ([GymFigure] mit dem Outfit des
## Konzern-Titels), das Gerät läuft mit seiner Action. E, Laufen oder das Ende der Ausdauer
## beenden die Einheit (Befehl `gym` mit `on = false`). Die Regeln (XP je Takt, SP-Kosten,
## Abo, Belegung) liegen im Core ([Character]); diese Klasse zeigt sie nur.

## Kurze Meldung ohne Taste (Übersetzungs-Key), z. B. „Ohne Gym-Abo …“.
signal notice(key: String)
## Einheit hat begonnen bzw. geendet (Gerät-ID aus `balance.json`).
signal started(device: String)
signal stopped(device: String)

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

var world: GameWorld = null
## Gerät in Benutzung (ID aus `balance.json`, "" = keins) und Sekunden seit dem Start.
var device: String = ""
var elapsed: float = 0.0
## Stand vor der Übung: der Spieler kehrt dorthin zurück.
var figure: GymFigure = null

var _camera: Camera3D = null
var _model: String = ""
var _stand: Vector3 = Vector3.ZERO
var _yaw: float = 0.0


func setup(p_world: GameWorld) -> void:
	name = "GymControl"
	world = p_world


## Die Halle (null, solange das Modell fehlt).
func hall() -> GymHall:
	return world.fleet_view.settlement.gym if world.fleet_view != null else null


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
	world.report_body()
	var r: CommandResult = GameManager.submit(GameCommand.gym(id, true))
	if not r.ok:
		notice.emit(REASON_KEYS.get(r.reason, "GYM_NOTICE_TIRED"))
		return false
	device = id
	_model = key
	elapsed = 0.0
	_stand = pose["stand"]
	_yaw = pose["yaw"]
	var rig: PlayerRig = world.rig
	rig.station_lock = true
	rig.place(_stand, _yaw)
	_make_camera(pose, key)
	# Gerät zuerst: die Figur greift beim Aufbau schon nach den bewegten Griffen.
	h.set_running(key, true)
	_make_figure(h, key)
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
	if _camera != null:
		_camera.queue_free()
		_camera = null
	var rig: PlayerRig = world.rig
	rig.station_lock = false
	rig.place(_stand, _yaw)
	rig.camera().visible = true
	rig.camera().make_current()
	world.report_body()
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
	world.add_child(_camera)
	var at: Vector3 = pose["camera"]
	var spot: Vector3 = pose["spot"]
	var height: float = LOOK_HEIGHT.get(key, 1.0)
	var aim: Vector3 = spot + Vector3(0.0, height, 0.0)
	_camera.global_position = at
	_camera.look_at(aim, Vector3.UP)
	_camera.make_current()
	# Die Ego-Kamera samt Werkzeug in der Hand bleibt für die Übungskamera unsichtbar.
	world.rig.camera().visible = false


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


func _process(delta: float) -> void:
	if not using():
		return
	elapsed += delta
	if not GameManager.is_running():
		stop()
		return
	var me: PlayerState = GameManager.session.state.player(GameManager.local_player())
	if me == null or me.gym != device:
		# Der Core hat die Einheit beendet (Erschöpfung, Fahrzeug, neue Partie).
		var tired: bool = me != null and me.exhausted
		stop(not tired)
		if tired:
			notice.emit("GYM_NOTICE_TIRED")
		return
	if figure != null:
		figure.advance(delta, elapsed)
	if Input.get_vector("move_left", "move_right", "move_back", "move_forward") != Vector2.ZERO:
		stop(true)

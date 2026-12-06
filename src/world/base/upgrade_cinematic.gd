class_name UpgradeCinematic
extends Node
## Umrüst-Moment (Paket B10, `docs/PLAN_BASIS.md` 2.1): nach dem Befehl `station_upgrade` fährt
## die Kamera zur Station, das Handwerkzeug verwandelt sich in die Maschine (Motor, Statuslampe
## springt grün), ein erstes Stück läuft allein durch, dann fährt die Kamera zurück. 3 Sekunden,
## jederzeit überspringbar (E, Leertaste, Klick). Die Zeit läuft über [method step], damit Tests und
## Screenshots Einzelbilder bekommen. Der Spielstand ist beim Start schon umgerüstet; die Ansicht
## der Station wartet bis zur Verwandlung ([member HandStationsView.holding]).

signal finished(station: String)

## Zeitplan (s): Anfahrt, Verwandlung, erstes Stück, Rückfahrt.
const FLY_IN_S: float = 0.8
const MORPH_AT_S: float = 0.8
const PIECE_AT_S: float = 1.6
const PIECE_S: float = 0.9
const FLY_OUT_AT_S: float = 2.6
const TOTAL_S: float = 3.2
## Standpunkt der Kamera (Koordinaten der Station, Front = −Z) und Blickziel.
const VANTAGE: Vector3 = Vector3(2.6, 2.3, -5.0)
const LOOK_AT: Vector3 = Vector3(0.0, 0.8, 0.0)
const FOV: float = 62.0

var station: String = ""
var t: float = 0.0
var active: bool = false

var _view: HandStationsView = null
var _rig: PlayerRig = null
var _node: HandStationNode = null
var _camera: Camera3D = null
var _from: Transform3D = Transform3D.IDENTITY
var _morphed: bool = false
var _piece: MeshInstance3D = null
var _piece_done: bool = false


func setup(p_view: HandStationsView, p_rig: PlayerRig) -> void:
	name = "UpgradeCinematic"
	_view = p_view
	_rig = p_rig


## Startet den Moment an Station [param id] (muss schon umgerüstet sein). false ohne Station.
func play(id: String) -> bool:
	if active or _view == null or not _view.nodes.has(id):
		return false
	station = id
	_node = _view.nodes[id]
	_view.holding = id
	active = true
	t = 0.0
	_morphed = false
	_piece_done = false
	_rig.station_lock = true
	_from = _rig.camera().global_transform
	_camera = Camera3D.new()
	_camera.name = "UpgradeCamera"
	_camera.fov = FOV
	_camera.near = 0.05
	_camera.far = 300.0
	_node.get_parent().add_child(_camera)
	_camera.global_transform = _from
	_camera.make_current()
	_rig.camera().visible = false
	_piece = _make_piece()
	_node.add_child(_piece)
	_piece.visible = false
	_sound(AudioCues.BUY, 1.0)
	return true


## Zeit um [param dt] weiter.
func step(dt: float) -> void:
	if not active:
		return
	t += dt
	if not _morphed and t >= MORPH_AT_S:
		_morphed = true
		_view.holding = ""
		_view.morph(station)
		_sound(AudioCues.RESOLVED, 0.9)
	_move_piece()
	_move_camera()
	if t >= TOTAL_S:
		finish()


## Abbrechen oder Ende: Zustand der Ansicht und der Kamera wiederherstellen.
func finish() -> void:
	if not active:
		return
	active = false
	_view.holding = ""
	_view.sync()
	if _node != null and not _node.automated:
		_node.set_automated(true)
	if _piece != null:
		_piece.queue_free()
		_piece = null
	if _camera != null:
		_camera.queue_free()
		_camera = null
	_rig.station_lock = false
	_rig.camera().visible = true
	_rig.camera().make_current()
	var id: String = station
	station = ""
	finished.emit(id)


func _vantage() -> Transform3D:
	var at: Vector3 = _node.to_global(VANTAGE)
	var look: Vector3 = _node.to_global(LOOK_AT)
	return Transform3D(Basis.looking_at(look - at, Vector3.UP), at)


func _move_camera() -> void:
	if _camera == null:
		return
	var v: Transform3D = _vantage()
	var k: float = 1.0
	if t < FLY_IN_S:
		k = _ease(t / FLY_IN_S)
		_camera.global_transform = _from.interpolate_with(v, k)
	elif t < FLY_OUT_AT_S:
		_camera.global_transform = v
	else:
		k = 1.0 - _ease((t - FLY_OUT_AT_S) / (TOTAL_S - FLY_OUT_AT_S))
		_camera.global_transform = _from.interpolate_with(v, k)


static func _ease(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


## Das erste Stück: ein Brett-Klotz, der auf der Station von links nach rechts läuft.
func _make_piece() -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.5, 0.18, 0.28)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(0.82, 0.62, 0.34)
	mesh.material = m
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "FirstPiece"
	mi.mesh = mesh
	return mi


func _move_piece() -> void:
	if _piece == null:
		return
	var k: float = (t - PIECE_AT_S) / PIECE_S
	_piece.visible = k >= 0.0 and k <= 1.0
	if not _piece.visible:
		return
	var half: float = maxf(_node.box.size.x * 0.5 + 0.4, 1.0)
	_piece.position = Vector3(lerpf(-half, half, k), _node.box.size.y * 0.55, _node.box.position.z)
	if k >= 0.95 and not _piece_done:
		_piece_done = true
		_node.work_pulse(true)
		_sound(AudioCues.COIN, 1.1)


func _sound(cue: String, pitch: float) -> void:
	if GameManager.is_running():
		AudioManager.play(cue, null, pitch)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var skip: bool = false
	if event is InputEventMouseButton:
		skip = (event as InputEventMouseButton).pressed
	elif event is InputEventKey:
		var k: InputEventKey = event
		skip = k.pressed and not k.echo and k.keycode in [KEY_E, KEY_SPACE, KEY_ENTER]
	if skip:
		finish()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	step(delta)

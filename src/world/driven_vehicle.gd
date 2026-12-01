class_name DrivenVehicle
extends Node3D
## Das eigene Fahrzeug von außen (Playtest-Runde 2, Paket A): Hero-Modell ([VehicleModels])
## mit der Spielfigur am Fahrersitz, folgt jedes Bild der [VehicleMotion] des [PlayerRig].
## Lage und Takte rechnet [VehiclePose]:
## - Bodenfahrzeuge liegen auf dem Gelände; Räder/Ketten drehen mit dem Tempo (Fahr-Animation,
##   bei Stillstand die Ruhe-Animation mit Motorzittern), Vorderräder und Lenkrad folgen dem
##   Lenkeinschlag (Animation `steer`, eigener Player).
## - Schweber neigen sich in Flugrichtung, Rotoren drehen mit der Leistung.
## - Flügler legen sich in die Kurve; Fahrwerk/Rampe in der Luft eingefahren (eigener Player).
## - Der Harvester greift beim Fällen mit dem Kran (`grab_tree`, eigener Player).
##
## Mehrere AnimationPlayer teilen sich ein Skelett: Jeder bekommt eine eigene Bibliothek, aus
## der Hauptbibliothek fallen die Spuren der Knochen, die ein Neben-Player bewegt.

## Neben-Animationen: Lenkung, Kran.
const STEER_ANIM: String = "steer"
const ACTION_ANIMS: Dictionary[String, String] = {"harvester": "grab_tree"}
## Unter diesem Tempo (m/s) läuft die Ruhe- statt der Fahr-Animation.
const MOVING_SPEED: float = 0.3

var id: String = ""
var model: Node3D = null
## Spielfigur(en) am Fahrer- (und Kopiloten-)Sitz.
var figures: Array[Node3D] = []
var _main: AnimationPlayer = null
var _steer: AnimationPlayer = null
var _pose: AnimationPlayer = null
var _action: AnimationPlayer = null
var _tilt: Vector2 = Vector2.ZERO
var _width: float = 2.0
var _length: float = 4.0
var _started: bool = false


## Baut das Modell des Fahrzeugs [param p_id] samt Figur.
func build(p_id: String) -> void:
	id = p_id
	name = "Driven_%s" % p_id
	model = VehicleModels.build(p_id)
	add_child(model)
	var box: AABB = VehicleModels.visible_bounds(model)
	_width = maxf(box.size.x, 1.0)
	_length = maxf(box.size.z, 1.0)
	# Erst den Player des Fahrzeugs holen: Die Figur bringt einen eigenen mit.
	_main = VehicleModels.player_of(model)
	figures = VehicleModels.seat_character(model, p_id)
	if _main == null:
		return
	var claimed: Dictionary[String, bool] = {}
	_steer = _side_player(STEER_ANIM, claimed)
	var park: String = VehicleModels.PARK_ANIMS.get(p_id, "") as String
	if park != "":
		_pose = _side_player(park, claimed)
	var act: String = ACTION_ANIMS.get(p_id, "") as String
	if act != "":
		_action = _side_player(act, claimed)
	_strip_main(claimed)
	if _steer != null:
		_steer.play(STEER_ANIM)
		_steer.speed_scale = 0.0
		_steer.seek(VehiclePose.steer_time(0.0, _len(_steer, STEER_ANIM)), true)
	if _pose != null:
		_pose.play(park)
		_pose.speed_scale = 0.0


## Länge (m) und Höhe (m) des Modells (Verfolgerkamera).
func size() -> Vector2:
	return Vector2(
		model.get_meta("length", _length) as float, model.get_meta("height", 2.0) as float
	)


## Ein Bild: Lage aus [param vm] ([param ground] = func(x, z) -> Oberfläche), Animationen.
## [param frame] rechnet die Fahrzeug-Koordinaten in die dieses Knotens um (das Rig hängt ihn
## als oberste Ebene ein: Lage des Welt-Knotens).
func follow(
	vm: VehicleMotion, ground: Callable, dt: float, frame: Transform3D = Transform3D.IDENTITY
) -> void:
	if model == null or vm == null:
		return
	var target: Vector2 = Vector2.ZERO
	match vm.mode:
		VehicleMotion.Mode.DRIVE:
			target = VehiclePose.ground_tilt(ground, vm.pos, vm.heading, _length, _width)
		VehicleMotion.Mode.HOVER:
			target = VehiclePose.hover_tilt(vm.vel, vm.heading, vm.v_max(), vm.is_landed())
		VehicleMotion.Mode.WING:
			target = VehiclePose.wing_tilt(vm.turn_rate, vm.climb_rate, vm.speed, vm.airborne)
	_tilt = target if not _started else VehiclePose.smooth(_tilt, target, dt)
	_started = true
	var at: Vector3 = vm.pos - Vector3(0.0, VehicleMotion.SEAT_HEIGHT, 0.0)
	transform = frame * Transform3D(VehiclePose.basis(vm.heading, _tilt), at)
	_animate(vm)


## Lage (Nicken, Rollen) des letzten Bildes (Tests).
func tilt() -> Vector2:
	return _tilt


func _animate(vm: VehicleMotion) -> void:
	if _main == null:
		return
	if vm.mode == VehicleMotion.Mode.DRIVE:
		var moving: bool = absf(vm.speed) > MOVING_SPEED
		var anim: String = (
			VehicleModels.RUN_ANIMS.get(id, "") as String
			if moving
			else str(model.get_meta("idle_anim", ""))
		)
		_play(anim, VehiclePose.wheel_rate(vm.speed) if moving else 1.0)
		if _steer != null:
			_steer.seek(VehiclePose.steer_time(vm.steer, _len(_steer, STEER_ANIM)), true)
		return
	if id != "orbital_ferry":
		_play(VehicleModels.RUN_ANIMS.get(id, "") as String, VehiclePose.spin_rate(vm.throttle))
	if _pose != null:
		var down: bool = vm.is_landed()
		var anim_name: StringName = _pose.current_animation
		_pose.seek(_len(_pose, anim_name) if down else 0.0, true)


func _play(anim: String, rate: float) -> void:
	if anim == "" or not _main.has_animation(anim):
		return
	if _main.current_animation != anim:
		_main.play(anim)
	_main.speed_scale = rate


## Neben-Animation (Harvester-Kran) von vorn abspielen; false, wenn es keine gibt.
func action() -> bool:
	if _action == null:
		return false
	var anim: String = ACTION_ANIMS.get(id, "") as String
	_action.stop()
	_action.play(anim)
	return true


## Name der laufenden Haupt-Animation und ihr Tempo (Tests).
func main_animation() -> String:
	return String(_main.current_animation) if _main != null else ""


func main_rate() -> float:
	return _main.speed_scale if _main != null else 0.0


## Lenk-Animation: aktuelle Zeit (Tests).
func steer_position() -> float:
	return _steer.current_animation_position if _steer != null else -1.0


## Eigener Player für die Animation [param anim] (nur ihre bewegten Spuren); deren Knochen
## kommen in [param claimed].
func _side_player(anim: String, claimed: Dictionary[String, bool]) -> AnimationPlayer:
	if not _main.has_animation(anim):
		return null
	var src: Animation = _main.get_animation(anim)
	var a: Animation = src.duplicate(true) as Animation
	a.loop_mode = Animation.LOOP_NONE
	for i: int in range(a.get_track_count() - 1, -1, -1):
		if _is_constant(a, i):
			a.remove_track(i)
		else:
			claimed[str(a.track_get_path(i))] = true
	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation(anim, a)
	var ap: AnimationPlayer = AnimationPlayer.new()
	ap.name = "Anim_" + anim
	_main.get_parent().add_child(ap)
	ap.root_node = _main.root_node
	ap.add_animation_library("", lib)
	return ap


## Hauptbibliothek ohne die Spuren, die Neben-Player bewegen.
func _strip_main(claimed: Dictionary[String, bool]) -> void:
	if claimed.is_empty():
		return
	var lib: AnimationLibrary = AnimationLibrary.new()
	for anim_name: StringName in _main.get_animation_list():
		var a: Animation = _main.get_animation(anim_name).duplicate(true) as Animation
		for i: int in range(a.get_track_count() - 1, -1, -1):
			if claimed.has(str(a.track_get_path(i))):
				a.remove_track(i)
		lib.add_animation(anim_name, a)
	var current: StringName = _main.current_animation
	for lib_name: StringName in _main.get_animation_library_list():
		_main.remove_animation_library(lib_name)
	_main.add_animation_library("", lib)
	if current != &"" and _main.has_animation(current):
		_main.play(current)


static func _is_constant(a: Animation, track: int) -> bool:
	var n: int = a.track_get_key_count(track)
	for k: int in range(1, n):
		if a.track_get_key_value(track, k) != a.track_get_key_value(track, 0):
			return false
	return true


static func _len(ap: AnimationPlayer, anim: StringName) -> float:
	return ap.get_animation(anim).length if ap.has_animation(anim) else 0.0

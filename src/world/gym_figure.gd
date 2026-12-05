class_name GymFigure
extends Node3D
## Die Spielfigur bei der Übung (M5.10 Teil B4): `character/player.glb` im Outfit des Konzern-Titels
## als Kind des Geräts, in dessen Koordinaten sie steht (Boden, `use_spot`). Die Bewegung kommt aus
## den Gym-Actions `character/player_gym.glb` (`scripts/blender/gym_anim.py`, gleiches Skelett):
## je Gerät eine Action, im Takt der Geräte-Action ([method GymHall.cycle_time]). Darüber legt ein
## Zwei-Knochen-IK ([method _solve]) die Hände an die Griffe des Geräts (`grip_l`, `grip_r`, die an
## den bewegten Knochen hängen) und auf der Hantelbank die Füße auf den Boden; Ellbogen und Knie
## beugen dabei in die Richtung, die die Action vorgibt. Läuft über `advance` mit der Zeit seit
## Übungsbeginn.

const ARM_L: String = "upperarm_l"
const ARM_R: String = "upperarm_r"
const LEG_L: String = "thigh_l"
const LEG_R: String = "thigh_r"
## Gym-Actions (nur Animationen, Spuren `player/Skeleton3D:<bone>` wie in `player.glb`).
const ANIM_PATH: String = "res://assets/models/character/player_gym.glb"
const ANIM_LIB: String = "gym"
## Action je Gerät.
const ANIMS: Dictionary[String, String] = {
	"gym_bench_press": "gym_bench",
	"gym_dumbbell_rack": "gym_curl",
	"gym_treadmill": "gym_jog",
	"gym_pullup_bar": "gym_pullup",
	"gym_punching_bag": "gym_punch",
	"gym_chop_stump": "gym_chop",
}
## Geräte, an deren Griffen die Hände liegen.
const GRIP_IK: PackedStringArray = [
	"gym_bench_press", "gym_dumbbell_rack", "gym_pullup_bar", "gym_chop_stump"
]
## Erster Key der Actions (Frame 1 bei 24 fps; der Export beginnt nicht bei 0).
const FRAME0: float = 1.0 / 24.0
## Boxsack: Treffer der linken/rechten Faust (s in `gym_punch`, Frames 9 und 33) und halbe Breite
## des Fensters, in dem die Faust per IK genau auf dem Sack landet.
const PUNCH_HITS: PackedFloat32Array = [9.0 / 24.0, 33.0 / 24.0]
const PUNCH_WINDOW: float = 0.14
## Hackstumpf: Schritte, in denen die vordere Hand den Stiel hinunter zur hinteren rutscht.
const SLIDE_STEPS: int = 12
## Handfläche vor dem Handgelenk und Knöchel über der Sohle (m).
const HAND_OFFSET: float = 0.07
const ANKLE_HEIGHT: float = 0.1
## Ersatz-Beugerichtung der Ellbogen und Knie (Skelett-Raum), falls die Action das Glied streckt.
const ELBOW_POLE: Vector3 = Vector3(0.5, -1.0, 0.5)
const KNEE_POLE: Vector3 = Vector3(0.0, 0.2, -1.0)
## Standpunkte der Figur je Gerät (Gerät-Koordinaten, Boden der Figur) und Blickrichtung (0 = −Z).
const STAND: Dictionary[String, Vector3] = {
	"gym_dumbbell_rack": Vector3(0.0, 0.0, -0.95),
	"gym_treadmill": Vector3(0.0, 0.205, 0.15),
	"gym_pullup_bar": Vector3(0.0, 0.22, 0.0),
	"gym_punching_bag": Vector3(0.0, 0.0, -0.85),
	"gym_chop_stump": Vector3(0.0, 0.0, -1.08),
}
const FACING_BACK: PackedStringArray = ["gym_dumbbell_rack", "gym_punching_bag", "gym_chop_stump"]

## Anhebung der Figur bei vollem Schwung (m) und Abklingzeit (s).
const KICK_RISE: float = 0.045
const KICK_DECAY_S: float = 0.25

static var _library: AnimationLibrary = null

var model: String = ""
var _hall: GymHall = null
var _device: Node3D = null
var _fig: Node3D = null
var _skel: Skeleton3D = null
var _player: AnimationPlayer = null
var _anim: String = ""
var _bones: Dictionary[String, int] = {}
## Ruhepose: Ursprung je Knochen im Skelett-Raum (Knochenlängen).
var _rest: Dictionary[int, Transform3D] = {}
var _grip_l: Node3D = null
var _grip_r: Node3D = null
## Schwung nach einem Treffer im Minigame (1 = voll), klingt in 0,25 s ab; hebt die Figur kurz an.
var _kick: float = 0.0


## Die Gym-Actions als Bibliothek (einmal geladen, von allen Figuren geteilt); null ohne Modell.
static func library() -> AnimationLibrary:
	if _library != null or not ResourceLoader.exists(ANIM_PATH):
		return _library
	var src: Node = (load(ANIM_PATH) as PackedScene).instantiate()
	var ap: AnimationPlayer = VehicleModels.player_of(src)
	if ap != null:
		_library = AnimationLibrary.new()
		for a: StringName in ap.get_animation_list():
			var anim: Animation = ap.get_animation(a).duplicate() as Animation
			anim.loop_mode = Animation.LOOP_NONE
			_library.add_animation(a, anim)
	src.free()
	return _library


## Figur aufbauen: [param p_model] ist der Modellname des Geräts (`gym_bench_press` …).
func setup(p_hall: GymHall, p_model: String, outfit: int) -> void:
	name = "GymFigure"
	_hall = p_hall
	model = p_model
	_device = p_hall.devices.get(p_model, null)
	_fig = VehicleModels.character(outfit)
	if _fig == null or _device == null:
		return
	add_child(_fig)
	_skel = _fig.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel != null:
		_skel.reset_bone_poses()
		for i: int in _skel.get_bone_count():
			_bones[_skel.get_bone_name(i)] = i
			_rest[i] = _skel.get_bone_global_rest(i)
	_setup_player()
	_grip_l = _device.find_child("grip_l", true, false) as Node3D
	_grip_r = _device.find_child("grip_r", true, false) as Node3D
	reparent_to(_device)
	advance(0.0, 0.0)


## AnimationPlayer der Figur: Sitz-Animation aus, Gym-Bibliothek dazu, Takt per Hand.
func _setup_player() -> void:
	_player = VehicleModels.player_of(_fig)
	var lib: AnimationLibrary = library()
	if _player == null:
		return
	_player.stop()
	var key: String = ANIMS.get(model, "")
	if lib == null or not lib.has_animation(key):
		_player.active = false
		return
	if not _player.has_animation_library(ANIM_LIB):
		_player.add_animation_library(ANIM_LIB, lib)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.active = true
	_anim = ANIM_LIB + "/" + key
	_player.play(_anim)


## Figur als Kind des Geräts (Koordinaten des Geräts).
func reparent_to(dev: Node3D) -> void:
	if get_parent() != null:
		get_parent().remove_child(self)
	dev.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO


## Läuft eine Gym-Action (false: Modell fehlt, nur Ruhepose mit IK).
func animated() -> bool:
	return _anim != ""


## Größter Abstand (m) Handfläche–Griff an Geräten mit Griffen (0 an den übrigen; Tests).
func grip_error() -> float:
	if _skel == null or not GRIP_IK.has(model):
		return 0.0
	var err: float = 0.0
	for side: int in 2:
		var grip: Node3D = _grip_l if side == 0 else _grip_r
		if grip != null:
			var up: String = ARM_L if side == 0 else ARM_R
			err = maxf(err, _hand_world(up).distance_to(_grip_target(up)))
	return err


## Zeit in der Action (s ab Frame 0) zur Übungszeit [param t].
func anim_time(t: float) -> float:
	if _player == null or _anim == "":
		return 0.0
	var length: float = _player.get_animation(_anim).length
	var c: float = _hall.cycle_time(model) if _hall != null else -1.0
	if c < 0.0:
		c = fposmod(t, length - FRAME0) + FRAME0
	return clampf(c, 0.0, length)


## Treffer im Minigame: Figur federt kurz hoch ([param strength] 0 bis 1).
func kick(strength: float) -> void:
	_kick = clampf(strength, 0.0, 1.0)


## Pose zur Zeit [param t] (s seit Beginn der Übung).
func advance(delta: float, t: float) -> void:
	if _skel == null or _device == null:
		return
	_kick = maxf(_kick - delta / KICK_DECAY_S, 0.0)
	_skel.reset_bone_poses()
	_place()
	var at: float = anim_time(t)
	if _anim != "":
		_player.seek(at, true)
	if model == "gym_bench_press":
		_arms_to_grips()
		_leg(LEG_L, _device_point("foot_l") + Vector3(0.0, ANKLE_HEIGHT, 0.0))
		_leg(LEG_R, _device_point("foot_r") + Vector3(0.0, ANKLE_HEIGHT, 0.0))
	elif model == "gym_punching_bag":
		_punch(at)
	elif GRIP_IK.has(model):
		_arms_to_grips()


# --- Lage und Kontakte ---------------------------------------------------------------------


## Lage der Figur im Gerät; die Bewegung des Körpers kommt aus der Action.
func _place() -> void:
	if model == "gym_bench_press":
		# Auf dem Rücken, Kopf zur Hantel (−Z), Front nach oben; Rücken liegt auf der Bank (0,48 m).
		var b: Basis = Basis(
			Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, -1.0, 0.0)
		)
		_fig.transform = Transform3D(b, Vector3(0.0, 0.6 + _kick * KICK_RISE, 1.4))
		return
	var yaw: float = PI if FACING_BACK.has(model) else 0.0
	var at: Vector3 = STAND.get(model, Vector3.ZERO)
	_fig.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, _kick * KICK_RISE, 0.0))


## Boxsack: die schlagende Faust landet im Trefferfenster genau auf dem Sack (`grip_l`/`grip_r`).
func _punch(at: float) -> void:
	for side: int in 2:
		var grip: Node3D = _grip_l if side == 0 else _grip_r
		if grip == null:
			continue
		var w: float = 1.0 - clampf(absf(at - PUNCH_HITS[side]) / PUNCH_WINDOW, 0.0, 1.0)
		if w <= 0.0:
			continue
		var up: String = ARM_L if side == 0 else ARM_R
		var hand: Vector3 = _hand_world(up)
		_arm(up, hand.lerp(grip.global_position, smoothstep(0.0, 1.0, w)))


func _arms_to_grips() -> void:
	if _grip_l != null:
		_arm(ARM_L, _grip_l.global_position)
	if _grip_r != null:
		_arm(ARM_R, _grip_target(ARM_R))


## Ziel der Hand [param upper_name] am Griff. Hackstumpf: die vordere (rechte) Hand rutscht beim
## Ausholen den Stiel hinunter zur hinteren, solange sie den Griff `grip_r` nicht erreicht (wie
## beim echten Hieb).
func _grip_target(upper_name: String) -> Vector3:
	var grip: Node3D = _grip_l if upper_name == ARM_L else _grip_r
	var at: Vector3 = grip.global_position
	if model != "gym_chop_stump" or upper_name != ARM_R or _grip_l == null:
		return at
	var up: int = _bones.get(upper_name, -1)
	var down: int = _bones.get(upper_name.replace("upperarm", "forearm"), -1)
	var end: int = _bones.get(upper_name.replace("upperarm", "wrist"), -1)
	if up < 0 or down < 0 or end < 0:
		return at
	var shoulder: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(up).origin
	var reach: float = (
		(_rest[down].origin - _rest[up].origin).length()
		+ (_rest[end].origin - _rest[down].origin).length()
		+ HAND_OFFSET
		- 0.01
	)
	var back: Vector3 = _grip_l.global_position
	for i: int in SLIDE_STEPS + 1:
		var p: Vector3 = at.lerp(back, float(i) / SLIDE_STEPS)
		if shoulder.distance_to(p) <= reach:
			return p
	return back


## Welt-Ort (global) eines Punkts im Koordinatensystem des Geräts.
func _device_point(key: String) -> Vector3:
	var n: Node3D = _device.find_child(key, true, false) as Node3D
	return n.global_position if n != null else _device.global_position


## Handfläche (global) in der aktuellen Pose: Handgelenk + [constant HAND_OFFSET] entlang des
## Unterarms.
func _hand_world(upper_name: String) -> Vector3:
	var fore: int = _bones.get(upper_name.replace("upperarm", "forearm"), -1)
	var wrist: int = _bones.get(upper_name.replace("upperarm", "wrist"), -1)
	if fore < 0 or wrist < 0:
		return _skel.global_position
	var f: Vector3 = _skel.get_bone_global_pose(fore).origin
	var w: Vector3 = _skel.get_bone_global_pose(wrist).origin
	return _skel.global_transform * (w + (w - f).normalized() * HAND_OFFSET)


# --- IK ------------------------------------------------------------------------------------


func _arm(upper_name: String, target_world: Vector3) -> void:
	var side: float = 1.0 if upper_name.ends_with("_r") else -1.0
	var pole: Vector3 = Vector3(ELBOW_POLE.x * side, ELBOW_POLE.y, ELBOW_POLE.z)
	var up: int = _bones.get(upper_name, -1)
	var down: int = _bones.get(upper_name.replace("upperarm", "forearm"), -1)
	var end: int = _bones.get(upper_name.replace("upperarm", "wrist"), -1)
	_solve(up, down, end, _to_skel(target_world), pole, HAND_OFFSET)


func _leg(upper_name: String, target_world: Vector3) -> void:
	var up: int = _bones.get(upper_name, -1)
	var down: int = _bones.get(upper_name.replace("thigh", "shin"), -1)
	var end: int = _bones.get(upper_name.replace("thigh", "foot"), -1)
	_solve(up, down, end, _to_skel(target_world), KNEE_POLE, 0.0)


func _to_skel(p: Vector3) -> Vector3:
	return _skel.global_transform.affine_inverse() * p


## Zwei-Knochen-IK im Skelett-Raum auf der aktuellen (animierten) Pose: Wurzel [param a]
## (Schulter/Hüfte), Mitte [param b] (Ellbogen/Knie), Ende [param c] (Handgelenk/Knöchel) auf
## [param target]. Die Beugerichtung kommt aus der Pose (animierter Ellbogen/animiertes Knie),
## [param pole] nur, wenn das Glied dort gestreckt ist; [param tip] = Strecke hinter dem Ende bis
## zum Ziel (Handfläche). Hand und Fuß behalten ihre Lage zum Unterarm/Schienbein.
func _solve(a: int, b: int, c: int, target: Vector3, pole: Vector3, tip: float) -> void:
	if a < 0 or b < 0 or c < 0:
		return
	var ga: Transform3D = _skel.get_bone_global_pose(a)
	var gb: Transform3D = _skel.get_bone_global_pose(b)
	var gc: Transform3D = _skel.get_bone_global_pose(c)
	var s: Vector3 = ga.origin
	var l1: float = (_rest[b].origin - _rest[a].origin).length()
	var l2: float = (_rest[c].origin - _rest[b].origin).length()
	var dir0: Vector3 = (target - s).normalized()
	var t: Vector3 = target - dir0 * tip
	var d: float = clampf((t - s).length(), 0.05, l1 + l2 - 0.002)
	var u: Vector3 = (t - s).normalized()
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var ang: float = acos(cos_a)
	var bend: Vector3 = gb.origin - s
	var p: Vector3 = bend - u * bend.dot(u)
	if p.length() < 0.02:
		p = pole - u * pole.dot(u)
	p = p.normalized() if p.length() > 1e-4 else Vector3.BACK
	var elbow: Vector3 = s + u * (l1 * cos_a) + p * (l1 * sin(ang))
	var wrist: Vector3 = s + u * d
	var ba: Basis = _aim(ga.basis, (elbow - s).normalized())
	var bb: Basis = _aim(gb.basis, (wrist - elbow).normalized())
	var bc: Basis = (bb * (gb.basis.orthonormalized().inverse() * gc.basis)).orthonormalized()
	_skel.set_bone_global_pose(a, Transform3D(ba, s))
	_skel.set_bone_global_pose(b, Transform3D(bb, elbow))
	_skel.set_bone_global_pose(c, Transform3D(bc, wrist))


## Basis mit Längsachse (Y) nach [param y]; die Querachse bleibt möglichst die von [param from]
## (keine Verdrehung um den Knochen).
func _aim(from: Basis, y: Vector3) -> Basis:
	var ref: Vector3 = from.x.normalized()
	var x: Vector3 = ref - y * ref.dot(y)
	if x.length() < 1e-4:
		x = from.z.normalized().cross(y)
	if x.length() < 1e-4:
		x = Vector3.RIGHT
	x = x.normalized()
	var z: Vector3 = x.cross(y)
	return Basis(x, y, z)

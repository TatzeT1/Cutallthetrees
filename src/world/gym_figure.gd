class_name GymFigure
extends Node3D
## Die Spielfigur bei der Übung (M5.10 Teil B4): `character/player.glb` im Outfit des Konzern-Titels
## als Kind des Geräts, in dessen Koordinaten sie steht (Boden, `use_spot`). Die Figur hat keine
## Gym-Actions; Arme und Beine folgen deshalb den Punkten des Geräts (`grip_l`, `grip_r`, die an
## den bewegten Knochen hängen) und einem kleinen Bewegungsplan je Gerät: ein Zwei-Knochen-IK
## ([method _solve]) setzt Oberarm/Unterarm und Oberschenkel/Schienbein, der Rumpf bleibt in der
## Ruhepose. Läuft über `advance` mit der Zeit seit Übungsbeginn.

const ARM_L: String = "upperarm_l"
const ARM_R: String = "upperarm_r"
const LEG_L: String = "thigh_l"
const LEG_R: String = "thigh_r"
## Handfläche vor dem Handgelenk und Knöchel über der Sohle (m).
const HAND_OFFSET: float = 0.07
const ANKLE_HEIGHT: float = 0.1
## Takt der Übungen (s je Wiederholung).
const CURL_PERIOD: float = 2.0
const PRESS_PERIOD: float = 2.0
const PULL_PERIOD: float = 2.4
const STRIDE_PERIOD: float = 0.667
const PUNCH_PERIOD: float = 0.9
const CHOP_PERIOD: float = 2.0
## Beuge-Richtung der Ellbogen und Knie (Skelett-Raum, vor Drehung der Figur).
const ELBOW_POLE: Vector3 = Vector3(0.5, -1.0, 0.5)
const KNEE_POLE: Vector3 = Vector3(0.0, 0.2, -1.0)

var model: String = ""
var _hall: GymHall = null
var _device: Node3D = null
var _fig: Node3D = null
var _skel: Skeleton3D = null
var _bones: Dictionary[String, int] = {}
## Ruhepose: Ursprung je Knochen im Skelett-Raum.
var _rest: Dictionary[int, Transform3D] = {}
var _grip_l: Node3D = null
var _grip_r: Node3D = null


## Figur aufbauen: [param p_model] ist der Modellname des Geräts (`gym_bench_press` …).
func setup(p_hall: GymHall, p_model: String, outfit: int) -> void:
	name = "GymFigure"
	_hall = p_hall
	model = p_model
	_device = p_hall.devices.get(p_model, null)
	_fig = VehicleModels.character(outfit)
	if _fig == null or _device == null:
		return
	var ap: AnimationPlayer = VehicleModels.player_of(_fig)
	if ap != null:
		ap.stop()
		ap.active = false
	add_child(_fig)
	_skel = _fig.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel != null:
		_skel.reset_bone_poses()
		for i: int in _skel.get_bone_count():
			_bones[_skel.get_bone_name(i)] = i
			_rest[i] = _skel.get_bone_global_rest(i)
	_grip_l = _device.find_child("grip_l", true, false) as Node3D
	_grip_r = _device.find_child("grip_r", true, false) as Node3D
	reparent_to(_device)
	advance(0.0, 0.0)


## Figur als Kind des Geräts (Koordinaten des Geräts).
func reparent_to(dev: Node3D) -> void:
	if get_parent() != null:
		get_parent().remove_child(self)
	dev.add_child(self)
	position = Vector3.ZERO
	rotation = Vector3.ZERO


## Pose zur Zeit [param t] (s seit Beginn der Übung).
func advance(_delta: float, t: float) -> void:
	if _skel == null or _device == null:
		return
	_skel.reset_bone_poses()
	match model:
		"gym_bench_press":
			_pose_bench()
		"gym_dumbbell_rack":
			_pose_standing(Vector3(0.0, 0.0, -0.95), PI, 0.0)
			_arms_to_grips()
			_legs_stand()
		"gym_treadmill":
			_pose_treadmill(t)
		"gym_pullup_bar":
			_pose_pullup(t)
		"gym_punching_bag":
			_pose_punch(t)
		"gym_chop_stump":
			_pose_standing(Vector3(0.0, 0.0, -1.08), PI, 0.0)
			_arms_to_grips()
			_legs_stand()


# --- Posen ---------------------------------------------------------------------------------


## Figur steht bei [param at] (Gerät-Koordinaten), Front nach [param yaw] (0 = −Z), [param lean]
## = Rumpfneigung nach vorn (rad, ganze Figur).
func _pose_standing(at: Vector3, yaw: float, lean: float) -> void:
	_fig.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -lean), at)


func _pose_bench() -> void:
	# Auf dem Rücken, Kopf zur Hantel (−Z), Front nach oben; Rücken liegt auf der Bank (0,48 m).
	var b: Basis = Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, -1.0, 0.0))
	_fig.transform = Transform3D(b, Vector3(0.0, 0.6, 1.4))
	_arms_to_grips()
	# Füße auf dem Boden neben dem Bankende, Knie angewinkelt.
	var fl: Vector3 = _device_point("foot_l")
	var fr: Vector3 = _device_point("foot_r")
	_leg(LEG_L, fl + Vector3(0.0, ANKLE_HEIGHT, 0.0), 1.0)
	_leg(LEG_R, fr + Vector3(0.0, ANKLE_HEIGHT, 0.0), 1.0)


func _pose_treadmill(t: float) -> void:
	_pose_standing(Vector3(0.0, 0.205, 0.15), 0.0, 0.08)
	var ph: float = t / STRIDE_PERIOD * TAU
	# Arme pendeln gegengleich zu den Beinen.
	for side: int in 2:
		var s: float = 1.0 if side == 0 else -1.0
		var sw: float = sin(ph + (0.0 if side == 0 else PI))
		var up: String = ARM_L if side == 0 else ARM_R
		var shoulder: Vector3 = _bone_world(up)
		_arm(up, shoulder + _fig_dir(Vector3(0.12 * s, -0.42, -0.02 - 0.28 * sw)), 1.0)
		var lift: float = maxf(sin(ph + (PI if side == 0 else 0.0)), 0.0)
		var foot: Vector3 = _fig_point(
			Vector3(
				0.1 * s, ANKLE_HEIGHT + 0.22 * lift, 0.34 * sin(ph + (PI if side == 0 else 0.0))
			)
		)
		_leg(LEG_L if side == 0 else LEG_R, foot, 1.0)


func _pose_pullup(t: float) -> void:
	var u: float = 0.5 - 0.5 * cos(t / PULL_PERIOD * TAU)
	# Hängt an der Stange (Griffe auf 2,30 m): unten Arme gestreckt, oben Kinn über der Stange.
	var lift: float = 0.42 + 0.3 * u
	_fig.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, lift, 0.0))
	_arms_to_grips()
	var sway: float = 0.06 * sin(t / PULL_PERIOD * TAU)
	_leg(LEG_L, _fig_point(Vector3(-0.09, 0.28 + 0.1 * u, 0.16 + sway)), 1.0)
	_leg(LEG_R, _fig_point(Vector3(0.09, 0.24 + 0.1 * u, 0.2 + sway)), 1.0)


func _pose_punch(t: float) -> void:
	# Kampfhaltung vor dem Sack (Front +Z), Rumpf dreht leicht mit dem Schlag.
	var cyc: float = t / PUNCH_PERIOD
	var hand: int = int(floorf(cyc)) % 2
	var f: float = cyc - floorf(cyc)
	# 0…0,35 ausholen, 0,35 Treffer, danach zurück.
	var reach: float = smoothstep(0.0, 0.3, f) * (1.0 - smoothstep(0.4, 0.8, f))
	var twist: float = (reach * 0.25) * (1.0 if hand == 0 else -1.0)
	_fig.transform = Transform3D(
		Basis(Vector3.UP, PI + twist) * Basis(Vector3.RIGHT, -0.12), Vector3(0.0, 0.0, -0.85)
	)
	for side: int in 2:
		var up: String = ARM_L if side == 0 else ARM_R
		var s: float = 1.0 if side == 0 else -1.0
		var guard: Vector3 = _fig_point(Vector3(0.14 * -s, 1.38, -0.34))
		var grip: Node3D = _grip_l if side == 0 else _grip_r
		var hit: Vector3 = grip.global_position if grip != null else guard
		var r: float = reach if side == hand else 0.0
		_arm(up, guard.lerp(hit, r), 1.0)
	_leg(LEG_L, _device_point("foot_l") + Vector3(0.0, ANKLE_HEIGHT, 0.0), 1.0)
	_leg(LEG_R, _device_point("foot_r") + Vector3(0.0, ANKLE_HEIGHT, 0.0), 1.0)


# --- Gliedmaßen ----------------------------------------------------------------------------


func _arms_to_grips() -> void:
	if _grip_l != null:
		_arm(ARM_L, _grip_l.global_position, 1.0)
	if _grip_r != null:
		_arm(ARM_R, _grip_r.global_position, 1.0)


func _legs_stand() -> void:
	_leg(LEG_L, _device_point("foot_l") + Vector3(0.0, ANKLE_HEIGHT, 0.0), 1.0)
	_leg(LEG_R, _device_point("foot_r") + Vector3(0.0, ANKLE_HEIGHT, 0.0), 1.0)


## Welt-Ort (global) eines Punkts im Koordinatensystem des Geräts.
func _device_point(key: String) -> Vector3:
	var n: Node3D = _device.find_child(key, true, false) as Node3D
	return n.global_position if n != null else _device.global_position


## Figur-Koordinaten (Boden der Figur) -> global.
func _fig_point(p: Vector3) -> Vector3:
	return _fig.global_transform * p


## Richtungsvektor in Figur-Koordinaten -> global (ohne Verschiebung).
func _fig_dir(v: Vector3) -> Vector3:
	return _fig.global_transform.basis * v


## Ort (global) des Knochens [param bone_name] in der Ruhepose (Schulter, Hüfte).
func _bone_world(bone_name: String) -> Vector3:
	var i: int = _bones.get(bone_name, -1)
	return _skel.global_transform * _rest[i].origin


func _arm(upper_name: String, target_world: Vector3, _w: float) -> void:
	var side: float = 1.0 if upper_name.ends_with("_r") else -1.0
	var pole: Vector3 = Vector3(ELBOW_POLE.x * side, ELBOW_POLE.y, ELBOW_POLE.z)
	var up: int = _bones.get(upper_name, -1)
	var down: int = _bones.get(upper_name.replace("upperarm", "forearm"), -1)
	var end: int = _bones.get(upper_name.replace("upperarm", "wrist"), -1)
	_solve(up, down, end, _to_skel(target_world), pole, HAND_OFFSET)


func _leg(upper_name: String, target_world: Vector3, _w: float) -> void:
	var up: int = _bones.get(upper_name, -1)
	var down: int = _bones.get(upper_name.replace("thigh", "shin"), -1)
	var end: int = _bones.get(upper_name.replace("thigh", "foot"), -1)
	_solve(up, down, end, _to_skel(target_world), KNEE_POLE, 0.0)


func _to_skel(p: Vector3) -> Vector3:
	return _skel.global_transform.affine_inverse() * p


## Zwei-Knochen-IK im Skelett-Raum: Wurzel [param a] (Schulter/Hüfte), Mitte [param b]
## (Ellbogen/Knie), Ende [param c] (Handgelenk/Knöchel) auf [param target]; [param pole] gibt die
## Beugerichtung; [param tip] = Strecke hinter dem Ende bis zum Ziel (Handfläche).
func _solve(a: int, b: int, c: int, target: Vector3, pole: Vector3, tip: float) -> void:
	if a < 0 or b < 0 or c < 0:
		return
	var s: Vector3 = _rest[a].origin
	var l1: float = (_rest[b].origin - s).length()
	var l2: float = (_rest[c].origin - _rest[b].origin).length()
	var to: Vector3 = target - s
	var dir0: Vector3 = to.normalized()
	var t: Vector3 = target - dir0 * tip
	var d: float = clampf((t - s).length(), 0.05, l1 + l2 - 0.002)
	var u: Vector3 = (t - s).normalized()
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var ang: float = acos(cos_a)
	var p: Vector3 = pole - u * pole.dot(u)
	p = p.normalized() if p.length() > 1e-4 else Vector3.BACK
	var elbow: Vector3 = s + u * (l1 * cos_a) + p * (l1 * sin(ang))
	var wrist: Vector3 = s + u * d
	_aim(a, s, (elbow - s).normalized())
	_aim(b, elbow, (wrist - elbow).normalized())
	# Handgelenk/Fuß: Ruhe-Ausrichtung behalten.
	var rb: Basis = _rest[c].basis
	_skel.set_bone_global_pose(c, Transform3D(rb, wrist))


## Knochen [param idx] an [param origin] so drehen, dass seine Längsachse (Y) nach [param y] zeigt;
## die Querachse bleibt möglichst die der Ruhepose.
func _aim(idx: int, origin: Vector3, y: Vector3) -> void:
	var rest_x: Vector3 = _rest[idx].basis.x
	var x: Vector3 = rest_x - y * rest_x.dot(y)
	if x.length() < 1e-4:
		x = Vector3.RIGHT
	x = x.normalized()
	var z: Vector3 = x.cross(y)
	_skel.set_bone_global_pose(idx, Transform3D(Basis(x, y, z), origin))

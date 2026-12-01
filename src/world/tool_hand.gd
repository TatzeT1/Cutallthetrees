class_name ToolHand
extends Node3D
## Ego-Hand am Werkzeug (Playtest-Runde 2, Paket Q, H4): rechte Hand im Arbeitshandschuh mit
## Unterarm aus dem Feierabend-Set (`assets/models/tools/hands/hand_right.glb`). Die Haltepose
## ([HandGrip]) wird einmal auf das Skelett gelegt (Finger je nach Griff weiter eingerollt), die
## Hand-Animationen laufen nicht. [HeldTool] hängt die Hand an den Wurzel-Bone des Werkzeugs, so
## folgt sie Schlag- und Begutachten-Animationen des Werkzeugs; das Empty `grip` der Hand sitzt
## dabei auf dem Griffpunkt ([method HandGrip.hand_in_tool]).

const MODEL: String = "res://assets/models/tools/hands/hand_right.glb"
## Pfad-Präfix der Bone-Spuren in den Actions des Modells.
const TRACK_PREFIX: String = "hand_right/Skeleton3D:"
## Spitzgriff: Lage der Daumenkuppe bzw. des Griffpunkts am Zeigefinger-Endglied (m entlang
## des Bones).
const PINCH_THUMB_TIP: float = 0.026
const PINCH_INDEX_AT: float = 0.012

var grip: HandGrip.Def = null
## Abknicken des Handgelenks (Grad je Bone-Achse x, y, z), je Bewegung aus [HeldTool].
var wrist: Vector3 = Vector3.ZERO
var _skel: Skeleton3D = null
var _grip_node: Node3D = null
var _model: Node3D = null
## Ruhe-Posen von Unterarm und Hand (nach Haltepose und Handgelenk), für [method follow_swing].
var _forearm_rest: Transform3D = Transform3D.IDENTITY
var _hand_rest: Transform3D = Transform3D.IDENTITY


func _init() -> void:
	name = "Hand"


## Hand mit dem Griff [param g] und dem abgeknickten Handgelenk [param p_wrist] (Grad);
## null, wenn das Modell fehlt.
static func create(g: HandGrip.Def, p_wrist: Vector3 = Vector3.ZERO) -> ToolHand:
	if not ResourceLoader.exists(MODEL):
		return null
	var h: ToolHand = ToolHand.new()
	h.grip = g
	h.wrist = p_wrist
	h._build()
	return h


func _build() -> void:
	_model = (load(MODEL) as PackedScene).instantiate() as Node3D
	AssetMeshes.toonify(_model)
	for n: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 0.2
	_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_grip_node = _model.find_child("grip", true, false) as Node3D
	var ap: AnimationPlayer = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		_apply_action(ap.get_animation(HandGrip.base_action(grip.pose)))
		# Die Pose steht; der Player würde sie sonst mit der Ruhepose überschreiben.
		ap.get_parent().remove_child(ap)
		ap.free()
	_apply_curl()
	if _skel != null and _skel.find_bone("forearm") >= 0 and _skel.find_bone("hand") >= 0:
		_forearm_rest = _skel.get_bone_pose(_skel.find_bone("forearm"))
		_hand_rest = _skel.get_bone_pose(_skel.find_bone("hand"))
	add_child(_model)


## Pose der Action [param anim] (erster Key je Bone-Spur) auf das Skelett legen.
func _apply_action(anim: Animation) -> void:
	if anim == null or _skel == null:
		return
	for t: int in anim.get_track_count():
		var path: String = String(anim.track_get_path(t))
		if not path.begins_with(TRACK_PREFIX) or anim.track_get_key_count(t) == 0:
			continue
		var bone: int = _skel.find_bone(path.trim_prefix(TRACK_PREFIX))
		if bone < 0:
			continue
		var v: Variant = anim.track_get_key_value(t, 0)
		match anim.track_get_type(t):
			Animation.TYPE_ROTATION_3D:
				_skel.set_bone_pose_rotation(bone, v as Quaternion)
			Animation.TYPE_POSITION_3D:
				_skel.set_bone_pose_position(bone, v as Vector3)


## Finger und Daumen des Griffs zusätzlich einrollen ([member HandGrip.Def.curl], `thumb`).
func _apply_curl() -> void:
	if _skel == null:
		return
	for f: String in HandGrip.FINGERS:
		for i: int in range(1, 4):
			_curl_bone("%s_%d" % [f, i], grip.curl)
	for i: int in range(1, 4):
		_curl_bone("thumb_%d" % i, grip.thumb)
	var hb: int = _skel.find_bone("hand")
	if hb >= 0 and wrist != Vector3.ZERO:
		var bend: Quaternion = Quaternion.from_euler(wrist * (PI / 180.0))
		_skel.set_bone_pose_rotation(hb, (_skel.get_bone_pose_rotation(hb) * bend).normalized())


func _curl_bone(bone_name: String, deg: float) -> void:
	var b: int = _skel.find_bone(bone_name)
	if b >= 0 and not is_zero_approx(deg):
		_skel.set_bone_pose_rotation(b, HandGrip.curl(_skel.get_bone_pose_rotation(b), deg))


## Lage des Empties `grip` in der Hand (Modellwurzel) bei der gesetzten Pose, ohne Szenenbaum:
## Kette der Bone-Posen bis `grip_bone`, dann der Versatz des Empties. Beim Spitzgriff
## ([method pinch_grip]) liegt der Griffpunkt zwischen Daumen- und Zeigefingerkuppe.
func grip_in_hand() -> Transform3D:
	if _skel == null or _grip_node == null:
		return Transform3D.IDENTITY
	if grip.pose == "pinch":
		return pinch_grip()
	var attach: Node3D = _grip_node.get_parent() as Node3D
	var off: Transform3D = _grip_node.transform
	if not (attach is BoneAttachment3D):
		off = attach.transform * off
	return _bone_in_model(_skel.find_bone("grip_bone")) * off


## Spitzgriff: Griffpunkt in der Mitte zwischen Daumenkuppe und dem Endglied des Zeigefingers,
## Gegenstand-oben (+Y) wie bei einem Stift von der Daumen-Zeigefinger-Beuge durch den
## Griffpunkt nach vorn, −Z vom Handteller weg.
func pinch_grip() -> Transform3D:
	var thumb: Vector3 = _bone_point("thumb_3", PINCH_THUMB_TIP)
	var index: Vector3 = _bone_point("index_3", PINCH_INDEX_AT)
	var at: Vector3 = (thumb + index) * 0.5
	var web: Vector3 = (_bone_point("index_1", 0.0) + _bone_point("thumb_2", 0.0)) * 0.5
	var along: Vector3 = (at - web).normalized()
	var side: Vector3 = (thumb - index)
	side = (side - along * side.dot(along)).normalized()
	# x = Richtung zum Daumen, y = entlang des Stifts, z = x × y.
	return Transform3D(Basis(side, along, side.cross(along)), at)


## Punkt [param along] m entlang des Bones [param bone_name] (Bone-Y) im Modellraum der Hand.
func _bone_point(bone_name: String, along: float) -> Vector3:
	return _bone_in_model(_skel.find_bone(bone_name)) * Vector3(0.0, along, 0.0)


## Lage des Bones [param bone] (gesetzte Pose) im Modellraum der Hand.
func _bone_in_model(bone: int) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var b: int = bone
	while b >= 0:
		t = _skel.get_bone_pose(b) * t
		b = _skel.get_bone_parent(b)
	return _skel_in_model() * t


## Unterarm beim Schwung nachführen ([method HandGrip.arm_follow]): [param model_cam] = Lage
## der Hand (Modellwurzel) relativ zur Kamera in Ruhe, [param swing] = Bewegung des Werkzeugs
## (geschwungen · Ruhe⁻¹), [param follow] = Anteil der Drehung, den der Arm mitmacht.
func follow_swing(model_cam: Transform3D, swing: Transform3D, follow: float) -> void:
	var fb: int = _skel.find_bone("forearm") if _skel != null else -1
	var hb: int = _skel.find_bone("hand") if _skel != null else -1
	if fb < 0 or hb < 0:
		return
	var skel_cam: Transform3D = model_cam * _skel_in_model()
	var poses: Array[Transform3D] = HandGrip.arm_follow(
		_forearm_rest, _hand_rest, skel_cam, swing, follow
	)
	_set_pose(fb, poses[0])
	_set_pose(hb, poses[1])


## Handgelenk und Ellbogen in Kamerakoordinaten bei der Ruhepose, wenn die Hand
## (Modellwurzel) bei [param model_cam] relativ zur Kamera liegt: [Handgelenk, Ellbogen].
func arm_line(model_cam: Transform3D) -> PackedVector3Array:
	var skel_cam: Transform3D = model_cam * _skel_in_model()
	return [skel_cam * (_forearm_rest * _hand_rest.origin), skel_cam * _forearm_rest.origin]


func _set_pose(bone: int, t: Transform3D) -> void:
	_skel.set_bone_pose_position(bone, t.origin)
	_skel.set_bone_pose_rotation(bone, t.basis.get_rotation_quaternion())


## Lage des Skeletts im Modellraum der Hand.
func _skel_in_model() -> Transform3D:
	var chain: Transform3D = Transform3D.IDENTITY
	var n: Node = _skel
	while n != null and n != _model:
		chain = (n as Node3D).transform * chain
		n = n.get_parent()
	return chain


## Dreiecke der Hand (Leistungsbudget, Tests).
func triangle_count() -> int:
	var total: int = 0
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		total += AssetMeshes.triangle_count((n as MeshInstance3D).mesh)
	return total

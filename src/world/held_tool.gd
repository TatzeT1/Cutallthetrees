class_name HeldTool
extends Node3D
## Werkzeug in der Hand (M3 Teil C, M5 Teil B, M5.6b): zu Fuß das Werkzeug der aktuellen Stufe
## der Werkzeug-Leiter (Zahnstocher … Kettensäge; Modell und Bewegung aus `asset_map.json`
## `held_tools`, eigene Modelle oder Platzhalter aus [LadderToolModels] bzw. [ToolModels]), ab
## dem Hubsteiger das Tablet mit der Freigabe-App ([method set_kind]); Schwung beim Klick, je
## Werkzeug eine eigene Bewegung ([ToolSwing]), Begutachten nach dem Kauf ([method inspect])
## und Wippen beim Gehen. Hängt an der Kamera des [PlayerRig]; die Ruhelage liegt unten rechts
## im Bild, die Bildmitte bleibt frei. Den Fällkopf der Kabine zeigt der Cockpitrahmen
## ([HarvesterArm]).
##
## Gag der rostigen Axt (`wobble`, Plan 2.2: „der Griff wackelt“): Nach jedem Schlag
## schlackert der Kopf auf dem Stiel nach (gedämpfte Schwingung).

## Ruhelage relativ zur Kamera (m bzw. rad).
const REST_POSITION: Vector3 = Vector3(0.24, -0.29, -0.55)
const REST_ROTATION: Vector3 = Vector3(0.12, 2.75, 0.32)
const SAW_POSITION: Vector3 = Vector3(0.27, -0.34, -0.72)
const SAW_ROTATION: Vector3 = Vector3(0.1, 2.0, 0.2)
## Tablet unten rechts, leicht zum Spieler gekippt.
const TABLET_POSITION: Vector3 = Vector3(0.34, -0.25, -0.62)
const TABLET_ROTATION: Vector3 = Vector3(-0.62, -0.32, -0.1)
## Ruhelagen der Leiter-Werkzeuge (M5.6b): [Position, Drehung] je Bewegung. Spitze Werkzeuge
## zeigen nach vorn zur Bildmitte, die Spaltaxt liegt weiter draußen (langer Stiel).
const LADDER_REST: Dictionary[ToolSwing.Style, Array] = {
	ToolSwing.Style.POKE: [Vector3(0.12, -0.13, -0.32), Vector3(-1.2, 0.5, 0.0)],
	ToolSwing.Style.SNIP: [Vector3(0.14, -0.15, -0.36), Vector3(-1.05, 0.45, 0.25)],
	ToolSwing.Style.STAB: [Vector3(0.14, -0.11, -0.36), Vector3(-1.1, 0.5, -1.2)],
	ToolSwing.Style.SLICE: [Vector3(0.17, -0.17, -0.42), Vector3(-1.25, 0.6, -1.45)],
	ToolSwing.Style.CLIP: [Vector3(0.17, -0.12, -0.5), Vector3(-0.75, 0.45, 0.25)],
	ToolSwing.Style.SAW_STROKE: [Vector3(0.2, -0.24, -0.48), Vector3(-1.2, 0.55, -1.5)],
	ToolSwing.Style.CHOP: [Vector3(0.22, -0.25, -0.48), Vector3(0.12, 2.75, 0.32)],
	ToolSwing.Style.HEAVY: [Vector3(0.27, -0.42, -0.7), Vector3(0.18, 2.75, 0.32)],
}
## Ruhelage der Hand (Paket Q, H4): [Position, Drehung] der Modellwurzel der Hand relativ zur
## Kamera je Bewegung. Bei Drehung null sitzt die Hand wie in der Vorschau des Feierabend-Sets
## (Unterarm von rechts unten, Stiel senkrecht); das Werkzeug ergibt sich aus dem Griff.
const HAND_REST: Dictionary[ToolSwing.Style, Array] = {
	ToolSwing.Style.POKE:
	[Vector3(0.15, -0.157, -0.361), Vector3(0.452, 0.381, 0.596), Vector3(0.0, 0.0, -40.0)],
	ToolSwing.Style.SNIP:
	[Vector3(0.14, -0.112, -0.406), Vector3(0.0, -0.14, 0.0), Vector3(-50.0, -30.0, 0.0)],
	ToolSwing.Style.STAB:
	[Vector3(0.14, -0.112, -0.406), Vector3(0.0, -0.14, 0.0), Vector3(-45.0, -30.0, 0.0)],
	ToolSwing.Style.SLICE:
	[Vector3(0.154, -0.14, -0.448), Vector3(0.0, -0.14, 0.0), Vector3(-55.0, -30.0, 0.0)],
	ToolSwing.Style.CLIP:
	[Vector3(0.14, -0.112, -0.406), Vector3(0.0, -0.14, 0.0), Vector3(-35.0, -30.0, 0.0)],
	ToolSwing.Style.SAW_STROKE:
	[Vector3(0.182, -0.196, -0.532), Vector3(0.0, -0.14, 0.0), Vector3(-60.0, -10.0, 0.0)],
	ToolSwing.Style.CHOP:
	[Vector3(0.18, -0.18, -0.48), Vector3(0.0, -0.14, 0.0), Vector3(-20.0, -20.0, 0.0)],
	ToolSwing.Style.AXE:
	[Vector3(0.204, -0.204, -0.54), Vector3(0.0, -0.14, 0.0), Vector3(-20.0, -15.0, 0.0)],
	ToolSwing.Style.HEAVY:
	[Vector3(0.24, -0.24, -0.66), Vector3(0.0, -0.14, 0.0), Vector3(-25.0, -15.0, 0.0)],
	ToolSwing.Style.SAW:
	[Vector3(0.21, -0.13, -0.42), Vector3(-0.342, 1.968, -1.493), Vector3(0.0, 0.0, 0.0)],
}
## Mindestabstand der Klinge vom Bildrand beim Schwung (Anteil der halben Bildhöhe; oben liegt
## der Kompass mit rund 12 % der halben Bildhöhe).
const TIP_MARGIN: float = 0.16
## Ecken der Hüllkörper ab diesem Anteil der größten Entfernung vom Griff zählen zur Klinge.
const HEAD_FRACTION: float = 0.85
## Anteil der Schwung-Drehung, den der Unterarm mitmacht (den Rest knickt das Handgelenk ab).
const ARM_FOLLOW: float = 0.35
## Lage des Knopfs auf dem Bildschirm (m) und wie tief er beim Tippen einsinkt.
const TABLET_BUTTON: Vector3 = Vector3(0.042, -0.01, 0.009)
const BUTTON_TRAVEL: float = 0.005
## Wackeln des losen Kopfes: Ausschlag (rad), Frequenz (Hz), Abklingen (1/s).
const WOBBLE_ANGLE: float = 0.22
const WOBBLE_HZ: float = 5.5
const WOBBLE_DECAY: float = 3.2

var level: int = -1
## ID des Werkzeugs zu Fuß (balance.json `tools`), "" ohne Eintrag in der asset_map.
var tool_id: String = ""
## Vergrößerung mit der Nahebene der Kamera ([method CockpitFrames.frame_scale]), damit das
## Werkzeug in großer Höhe nicht vor der Nahebene abgeschnitten wird.
var view_scale: float = 1.0
var style: ToolSwing.Style = ToolSwing.Style.AXE
var kind: ToolSwing.Kind = ToolSwing.Kind.AXE

var _model: Node3D = null
var _head: Node3D = null
var _jaw: Node3D = null
var _button: MeshInstance3D = null
## Eigenes Werkzeug-Modell (M5.5b/M5.6b, mit AnimationPlayer) oder null.
var _user: Node3D = null
## Ego-Hand am Werkzeug (Paket Q, H4) oder null (Tablet, Platzhalter).
var _hand: ToolHand = null
## Lage der Hand im Werkzeug-Raum (Ruhe), daraus folgt die Ruhelage des Werkzeugs.
var _hand_in_tool: Transform3D = Transform3D.IDENTITY
## Drehpunkt der Schwünge im Werkzeug-Raum (mit Hand der Griffpunkt, sonst der Ursprung) und
## Spitze bzw. Klinge des Werkzeugs, die im Bild bleiben soll ([method HandGrip.fit_factor]):
## der entfernteste Punkt und alle Ecken des Kopfs.
var _pivot: Vector3 = Vector3.ZERO
var _tip: Vector3 = Vector3.ZERO
var _tips: PackedVector3Array = []
var _def: AssetMap.HeldToolDef = null
var _wobbly: bool = false
var _swing_t: float = INF
var _wobble_t: float = INF
var _inspect_t: float = INF
var _walk_phase: float = 0.0
var _time: float = 0.0
var _moving: float = 0.0


func _init() -> void:
	name = "Tool"
	set_level(0)


## Bewegung des Werkzeugs zu Fuß auf der Leiter-Stufe [param p_level] (Axt ohne Eintrag).
static func foot_style(p_level: int) -> ToolSwing.Style:
	var d: AssetMap.HeldToolDef = AssetMap.shared().held_tool(p_level)
	return ToolSwing.style_named(d.motion) if d != null else ToolSwing.Style.AXE


## Anzahl der Leiter-Stufen mit Ego-Werkzeug (Einträge in `held_tools`).
static func levels() -> int:
	return maxi(AssetMap.shared().held_tools.size(), 1)


## Zeigt das Werkzeug der Stufe [param p_level] (0-basiert, Index in tools aus
## balance.json). Mit dem Tablet ([method set_kind]) merkt es sich nur die Stufe.
func set_level(p_level: int) -> void:
	var l: int = clampi(p_level, 0, levels() - 1)
	if l == level:
		return
	level = l
	_def = AssetMap.shared().held_tool(l)
	tool_id = _def.tool if _def != null else ""
	if kind != ToolSwing.Kind.TABLET:
		kind = ToolSwing.kind_for(0, foot_style(l))
		_rebuild()


## Werkzeugart zeigen ([method ToolSwing.kind_for]): Werkzeug der Stufe oder das Tablet. Der
## Fällkopf ([constant ToolSwing.Kind.HARVESTER]) gehört zum Cockpitrahmen; dann bleibt das
## Modell, und das Rig blendet das Werkzeug aus.
func set_kind(p_kind: ToolSwing.Kind) -> void:
	if p_kind == ToolSwing.Kind.HARVESTER:
		return
	if p_kind != ToolSwing.Kind.TABLET:
		p_kind = ToolSwing.kind_for(0, foot_style(level))
	if p_kind == kind and _model != null:
		return
	kind = p_kind
	_rebuild()


func _rebuild() -> void:
	_wobble_t = INF
	_swing_t = INF
	_inspect_t = INF
	if _model != null:
		remove_child(_model)
		_model.free()
	_model = Node3D.new()
	_model.name = "Model"
	_head = null
	_jaw = null
	_button = null
	_user = null
	_hand = null
	_pivot = Vector3.ZERO
	_tip = Vector3.ZERO
	_tips = []
	_wobbly = false
	if kind == ToolSwing.Kind.TABLET:
		style = ToolSwing.Style.TABLET
		_user = ToolModels.user_tool("tablet")
		if _user != null:
			_wrap(_user, "Tablet")
		else:
			_add_mesh(_model, ToolModels.tablet(), "Tablet")
			_button = _add_mesh(_model, ToolModels.tablet_button(), "Button")
			_button.position = TABLET_BUTTON
	else:
		style = foot_style(level)
		_build_foot()
	add_child(_model)
	_play("idle")
	_apply(ToolSwing.Pose.new(), Vector3.ZERO)


## Werkzeug zu Fuß: eigenes Modell aus der asset_map, sonst Platzhalter bzw. prozedurale Axt
## oder Kettensäge. Das ganze Werkzeug hängt als „Kopf“ am Modell (der Wackel-Gag dreht es).
func _build_foot() -> void:
	_wobbly = _def != null and _def.wobble
	_user = ToolModels.held_scene(_def)
	if _user != null:
		_head = _wrap(_user, "Head")
		_attach_hand()
		return
	var id: String = tool_id
	if LadderToolModels.has(id):
		var ph: Node3D = LadderToolModels.build(id)
		_head = _wrap(ph, "Head")
		_jaw = ph.get_node_or_null("Jaw") as Node3D
		return
	if style == ToolSwing.Style.SAW:
		_add_mesh(_model, ToolModels.chainsaw(), "Saw")
		return
	var look: int = 1 if _def != null and _def.tint == "rust" else 2
	_add_mesh(_model, ToolModels.axe_handle(look), "Handle")
	_head = _add_mesh(_model, ToolModels.axe_head(look), "Head")
	_head.position = Vector3(0.0, ToolModels.HEAD_Y, 0.0)


## Hand an den Wurzel-Bone des eigenen Werkzeugs hängen (folgt so dessen Animationen); das
## Empty `grip` der Hand landet auf dem Griffpunkt des Werkzeugs ([method HandGrip.hand_in_tool]).
## Ein vergrößertes Werkzeug ([member HandGrip.Def.scale], Zahnstocher) behält eine normal große
## Hand.
func _attach_hand() -> void:
	var model: Node3D = _user.get_child(0) as Node3D if _user.get_child_count() > 0 else null
	var wrist: Vector3 = HAND_REST[style][2] if HAND_REST.has(style) else Vector3.ZERO
	_hand = ToolHand.create(_def.grip, wrist) if model != null else null
	if _hand == null:
		return
	model.scale = Vector3.ONE * _def.grip.scale
	var attach: Node3D = _tool_root(model)
	var root: Transform3D = _user.transform * model.transform
	var want: Transform3D = (
		Transform3D(root.basis.orthonormalized(), root.origin)
		* HandGrip.hand_in_tool(_def.grip, _hand.grip_in_hand(), root.basis.get_scale().x)
	)
	var chain: Transform3D = root
	if attach != model:
		chain = root * _relative(attach, model)
	_hand.transform = chain.affine_inverse() * want
	_hand_in_tool = want
	_pivot = (want * _hand.grip_in_hand()).origin
	_find_tips(model)
	attach.add_child(_hand)
	_strip_root_motion(model)


## Mit Hand schwingen Schlag und Begutachten prozedural (Hand und Unterarm folgen,
## [method HandGrip.arm_follow]); die Aktionen des Modells drehten das Werkzeug samt Hand um den
## Griff. Deshalb verlieren sie die Spuren des Wurzel-Bones; Schneiden, Schlaufe, Kette und
## Vibration bleiben. Die Bibliothek wird kopiert, die importierte Szene bleibt unverändert.
static func _strip_root_motion(model: Node3D) -> void:
	for n: Node in model.find_children("*", "AnimationPlayer", true, false):
		var ap: AnimationPlayer = n as AnimationPlayer
		if not ap.has_animation_library(&""):
			continue
		var src: AnimationLibrary = ap.get_animation_library(&"")
		var lib: AnimationLibrary = AnimationLibrary.new()
		for anim_name: StringName in src.get_animation_list():
			var a: Animation = src.get_animation(anim_name).duplicate() as Animation
			for t: int in range(a.get_track_count() - 1, -1, -1):
				if String(a.track_get_path(t)).ends_with(":root"):
					a.remove_track(t)
			lib.add_animation(anim_name, a)
		ap.remove_animation_library(&"")
		ap.add_animation_library(&"", lib)


## Spitze des Werkzeugs im Werkzeug-Raum: die vom Griffpunkt am weitesten entfernte Ecke der
## Modell-Hüllkörper, dazu alle Ecken des Kopfs bzw. der Klinge ([method HandGrip.head_points]).
func _find_tips(model: Node3D) -> void:
	var corners: PackedVector3Array = []
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var xf: Transform3D = _relative(mi, self)
		var box: AABB = mi.get_aabb()
		for c: int in 8:
			corners.append(xf * box.get_endpoint(c))
	_tips = HandGrip.head_points(corners, _pivot, HEAD_FRACTION)
	_tip = _pivot
	for q: Vector3 in _tips:
		if q.distance_squared_to(_pivot) > _tip.distance_squared_to(_pivot):
			_tip = q


## Knoten, dem die Hand folgt: Anhänger des Wurzel-Bones („root“, bei der Kettensäge „body“)
## oder das Modell selbst (Äxte ohne Skelett).
static func _tool_root(model: Node3D) -> Node3D:
	for bone: String in ["root", "body"]:
		for n: Node in model.find_children("*", "BoneAttachment3D", true, false):
			if (n as BoneAttachment3D).bone_name == bone:
				return n as Node3D
	return model


## Lage von [param node] relativ zu seinem Vorfahren [param ancestor].
static func _relative(node: Node3D, ancestor: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != ancestor:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Hand am Werkzeug (null beim Tablet oder ohne Modell), für Tests und Screenshots.
func hand() -> ToolHand:
	return _hand


## Startet einen Schwung (Klick). Ein laufender Leiter-Schwung, der noch nicht getroffen hat,
## läuft weiter ([method ToolSwing.may_restart]).
func swing() -> void:
	if kind != ToolSwing.Kind.TABLET and not ToolSwing.may_restart(style, _swing_t):
		return
	_swing_t = 0.0
	_inspect_t = INF
	if kind == ToolSwing.Kind.TABLET:
		ToolModels.play(_user, "Press", true)
		return
	if style != ToolSwing.Style.SAW:
		_play("strike", true)
	if _wobbly:
		_wobble_t = -ToolSwing.AXE_HIT


## Begutachten (nach dem Kauf eines neuen Werkzeugs): ins Bild heben und einmal drehen; bei
## eigenen Modellen die Aktion „inspect“.
func inspect() -> void:
	if kind == ToolSwing.Kind.TABLET:
		return
	_inspect_t = 0.0
	_play("inspect", true)


## true, solange das Werkzeug begutachtet wird.
func is_inspecting() -> bool:
	return _inspect_t < ToolSwing.INSPECT_DURATION


## Setzt den Schwung auf [param t] s (Screenshots, Tests) und zeigt die Pose sofort.
func seek_swing(t: float) -> void:
	_swing_t = maxf(t, 0.0)
	_apply(ToolSwing.pose(style, _swing_t), Vector3.ZERO)


## Setzt das Begutachten auf [param t] s (Screenshots, Tests) und zeigt die Pose sofort.
func seek_inspect(t: float) -> void:
	_swing_t = INF
	_inspect_t = clampf(t, 0.0, ToolSwing.INSPECT_DURATION)
	_apply(ToolSwing.Pose.new(), Vector3.ZERO)


## Pose neu anwenden (z. B. nach geänderter [member view_scale]).
func refresh() -> void:
	_apply(ToolSwing.pose(style, _swing_t if _swing_t < INF else -1.0), Vector3.ZERO)


## Beendet einen laufenden Schwung sofort (Werkzeug in Ruhe).
func stop_swing() -> void:
	if _swing_t == INF:
		return
	_swing_t = INF
	_apply(ToolSwing.pose(style, -1.0), Vector3.ZERO)
	if style != ToolSwing.Style.SAW:
		_play("idle")


## true während eines Schwungs.
func is_swinging() -> bool:
	return _swing_t < ToolSwing.duration(style)


## Bewegung weiterführen: [param delta] s, [param moving] 0..1 (Gehgeschwindigkeit
## relativ), [param step] zurückgelegter Weg in diesem Bild (m).
func advance(delta: float, moving: float, step: float) -> void:
	_time += delta
	_walk_phase += step
	_moving = lerpf(_moving, clampf(moving, 0.0, 1.0), clampf(delta * 8.0, 0.0, 1.0))
	if _swing_t < INF:
		_swing_t += delta
		if _swing_t >= ToolSwing.duration(style):
			_swing_t = INF
			if style != ToolSwing.Style.SAW:
				_play("idle")
	if _inspect_t < INF:
		_inspect_t += delta
		if _inspect_t >= ToolSwing.INSPECT_DURATION:
			_inspect_t = INF
			_play("idle")
	if _wobble_t < INF:
		_wobble_t += delta
		if _wobble_t > 3.0:
			_wobble_t = INF
	var p: ToolSwing.Pose = ToolSwing.pose(style, _swing_t if _swing_t < INF else -1.0)
	_apply(p, ToolSwing.bob(_walk_phase, _moving, _time))
	if style == ToolSwing.Style.SAW and not is_inspecting():
		_play("strike" if is_swinging() else "idle")


## Aktueller Ausschlag des losen Kopfes (rad), für Tests.
func wobble_angle() -> float:
	if _wobble_t == INF or _wobble_t < 0.0:
		return 0.0
	return WOBBLE_ANGLE * exp(-_wobble_t * WOBBLE_DECAY) * sin(_wobble_t * TAU * WOBBLE_HZ)


## Öffnung der Scheren-Hälfte (0..1, 0 ohne bewegliche Hälfte), für Tests.
func jaw_open() -> float:
	return ToolSwing.jaw(style, _swing_t if _swing_t < INF else -1.0) if _jaw != null else 0.0


## Hat das Werkzeug eine bewegliche Scheren-Hälfte?
func has_jaw() -> bool:
	return _jaw != null


## Ist das eigene Modell (statt eines Platzhalters) im Bild?
func has_user_model() -> bool:
	return _user != null


## Ruhelage des Werkzeugs relativ zur Kamera: mit Hand aus [constant HAND_REST] und dem Griff,
## sonst die festen Ruhelagen der Platzhalter.
func rest_transform() -> Transform3D:
	if _hand != null and HAND_REST.has(style):
		var hr: Array = HAND_REST[style]
		var h: Transform3D = Transform3D(Basis.from_euler(hr[1] as Vector3), hr[0] as Vector3)
		return h * _hand_in_tool.affine_inverse()
	var rest_pos: Vector3 = REST_POSITION
	var rest: Vector3 = REST_ROTATION
	match kind:
		ToolSwing.Kind.SAW:
			rest_pos = SAW_POSITION
			rest = SAW_ROTATION
		ToolSwing.Kind.TABLET:
			rest_pos = TABLET_POSITION
			rest = TABLET_ROTATION
		_:
			if LADDER_REST.has(style):
				rest_pos = LADDER_REST[style][0]
				rest = LADDER_REST[style][1]
	return Transform3D(Basis.from_euler(rest), rest_pos)


## Sichtfeld der Kamera (Grad), Seitenverhältnis und Mindestabstand der Klinge vom Bildrand.
func view_frame() -> Vector3:
	var fov: float = ViewEnvelope.FOV
	var aspect: float = 16.0 / 9.0
	var cam: Camera3D = get_parent() as Camera3D
	if cam != null:
		fov = cam.fov
	if is_inside_tree():
		var size: Vector2 = get_viewport().get_visible_rect().size
		if size.y > 0.0:
			aspect = size.x / size.y
	return Vector3(fov, aspect, TIP_MARGIN)


## Spitze des Werkzeugs in Kamerakoordinaten bei der aktuellen Lage (Tests, Screenshots).
func tip_in_camera() -> Vector3:
	return transform * _tip


## Kleinster Randabstand der Klingen-Ecken bei der aktuellen Lage ([method HandGrip.min_margin],
## Anteil der halben Bildhöhe bzw. -breite); 1 ohne Hand.
func tip_margin() -> float:
	var v: Vector3 = view_frame()
	return HandGrip.min_margin(transform, _tips, v.x, v.y)


## Begutachten mit Hand: Werkzeug um die Achse des Unterarms durch das Handgelenk gedreht
## ([method HandGrip.twisted]), so begrenzt, dass die Klinge im Bild bleibt.
func _inspect_pose(rest: Transform3D, look: ToolSwing.Pose) -> Transform3D:
	var arm: PackedVector3Array = _hand.arm_line(rest * _hand_in_tool)
	var axis: Vector3 = arm[0] - arm[1]
	var k: float = HandGrip.fit_twist(
		rest, arm[0], axis, look.rotation.x, look.offset, _tips, view_frame()
	)
	return HandGrip.twisted(rest, arm[0], axis, look.rotation.x * k, look.offset * k)


func _apply(p: ToolSwing.Pose, bob: Vector3) -> void:
	var rest: Transform3D = rest_transform()
	if kind == ToolSwing.Kind.TABLET:
		bob *= 0.3
	var it: float = _inspect_t if _inspect_t < INF else -1.0
	var xf: Transform3D
	var follow: float = ARM_FOLLOW
	if _hand != null and it > 0.0:
		# Begutachten mit Hand: Drehung im Handgelenk um den Unterarm (Paket Q, H4).
		xf = _inspect_pose(rest, ToolSwing.inspect_hand(it))
		follow = 1.0
	else:
		var look: ToolSwing.Pose = ToolSwing.inspect(it) if _hand == null else ToolSwing.Pose.new()
		var rot: Vector3 = p.rotation + look.rotation
		var off: Vector3 = p.offset + look.offset
		if _hand != null and (rot != Vector3.ZERO or off != Vector3.ZERO):
			# Ausholen begrenzen: die Klinge bleibt im Bild (Paket Q, H4).
			var k: float = HandGrip.fit_factor(rest, _pivot, rot, off, _tips, view_frame())
			rot *= k
			off *= k
		# Schwung um die Querachse der Kamera, Drehpunkt mit Hand am Griff.
		xf = HandGrip.posed(rest, _pivot, rot, off)
	xf.origin += bob
	position = xf.origin * view_scale
	basis = xf.basis.scaled(Vector3.ONE * view_scale)
	if _hand != null:
		# Der Unterarm schwingt nur zum Teil mit, den Rest macht das Handgelenk.
		_hand.follow_swing(rest * _hand_in_tool, xf * rest.affine_inverse(), follow)
	if _head != null:
		_head.rotation = Vector3(0.0, 0.0, wobble_angle())
	if _jaw != null:
		_jaw.rotation = Vector3(0.0, 0.0, LadderToolModels.JAW_OPEN * jaw_open())
	if _button != null:
		var press: float = p.rotation.x / 0.12 if kind == ToolSwing.Kind.TABLET else 0.0
		_button.position = (
			TABLET_BUTTON - Vector3(0.0, 0.0, BUTTON_TRAVEL * clampf(press, 0.0, 1.0))
		)


## Aktion [param action] (idle, strike, inspect) am eigenen Modell abspielen, falls vorhanden.
func _play(action: String, restart: bool = false) -> void:
	if _user == null or _def == null or kind == ToolSwing.Kind.TABLET:
		return
	var anim: String = _def.actions.get(action, "")
	if ToolModels.has_animation(_user, anim):
		ToolModels.play(_user, anim, restart)


## Hängt das Modell [param user] unter einen Knoten [param node_name] an das Modell.
func _wrap(user: Node3D, node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	n.add_child(user)
	_model.add_child(n)
	return n


func _add_mesh(parent: Node3D, mesh: Mesh, node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

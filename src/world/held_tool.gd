class_name HeldTool
extends Node3D
## Werkzeug in der Hand (M3 Teil C, M5 Teil B): zu Fuß das Modell je Klick-Werkzeug
## ([ToolModels]: Axt oder Motorsäge), ab dem Hubsteiger das Tablet mit der Freigabe-App
## ([method set_kind]); Schwung beim Klick und Wippen beim Gehen ([ToolSwing]). Hängt an der
## Kamera des [PlayerRig]; die Ruhelage liegt unten rechts im Bild, die Bildmitte
## bleibt frei. Den Fällkopf der Kabine zeigt der Cockpitrahmen ([HarvesterArm]).
##
## Gag der stumpfen Axt (Plan 2.2: „der Griff wackelt“): Nach jedem Schlag schlackert der
## Kopf auf dem Stiel nach (gedämpfte Schwingung).

## Ruhelage relativ zur Kamera (m bzw. rad).
const REST_POSITION: Vector3 = Vector3(0.24, -0.29, -0.55)
const REST_ROTATION: Vector3 = Vector3(0.12, 2.75, 0.32)
const SAW_POSITION: Vector3 = Vector3(0.27, -0.34, -0.72)
const SAW_ROTATION: Vector3 = Vector3(0.1, 1.78, 0.08)
## Tablet unten rechts, leicht zum Spieler gekippt.
const TABLET_POSITION: Vector3 = Vector3(0.34, -0.25, -0.62)
const TABLET_ROTATION: Vector3 = Vector3(-0.62, -0.32, -0.1)
## Lage des Knopfs auf dem Bildschirm (m) und wie tief er beim Tippen einsinkt.
const TABLET_BUTTON: Vector3 = Vector3(0.042, -0.01, 0.009)
const BUTTON_TRAVEL: float = 0.005
## Wackeln des losen Kopfes: Ausschlag (rad), Frequenz (Hz), Abklingen (1/s).
const WOBBLE_ANGLE: float = 0.22
const WOBBLE_HZ: float = 5.5
const WOBBLE_DECAY: float = 3.2

var level: int = -1
## Vergrößerung mit der Nahebene der Kamera ([method CockpitFrames.frame_scale]), damit das
## Werkzeug in großer Höhe nicht vor der Nahebene abgeschnitten wird.
var view_scale: float = 1.0
var style: ToolSwing.Style = ToolSwing.Style.AXE
var kind: ToolSwing.Kind = ToolSwing.Kind.AXE

var _model: Node3D = null
var _head: Node3D = null
var _button: MeshInstance3D = null
## Eigenes Werkzeug-Modell (M5.5b, mit AnimationPlayer) oder null.
var _user: Node3D = null
var _swing_t: float = INF
var _wobble_t: float = INF
var _walk_phase: float = 0.0
var _time: float = 0.0
var _moving: float = 0.0


func _init() -> void:
	name = "Tool"
	set_level(0)


## Zeigt das Werkzeug der Stufe [param p_level] (0-basiert, Index in tools aus
## balance.json; ab der vierten Stufe die Motorsäge). Gilt für Axt und Säge; mit dem
## Tablet ([method set_kind]) merkt es sich nur die Stufe.
func set_level(p_level: int) -> void:
	var l: int = clampi(p_level, 0, ToolModels.LEVELS - 1)
	if l == level:
		return
	level = l
	if kind != ToolSwing.Kind.TABLET:
		kind = ToolSwing.Kind.SAW if ToolModels.is_saw(l) else ToolSwing.Kind.AXE
		_rebuild()


## Werkzeugart zeigen ([method ToolSwing.kind_for]): Axt/Säge nach der Stufe oder das
## Tablet. Der Fällkopf ([constant ToolSwing.Kind.HARVESTER]) gehört zum Cockpitrahmen;
## dann bleibt das Modell, und das Rig blendet das Werkzeug aus.
func set_kind(p_kind: ToolSwing.Kind) -> void:
	if p_kind == ToolSwing.Kind.HARVESTER:
		return
	if p_kind != ToolSwing.Kind.TABLET:
		p_kind = ToolSwing.Kind.SAW if ToolModels.is_saw(level) else ToolSwing.Kind.AXE
	if p_kind == kind and _model != null:
		return
	kind = p_kind
	_rebuild()


func _rebuild() -> void:
	_wobble_t = INF
	_swing_t = INF
	if _model != null:
		remove_child(_model)
		_model.free()
	_model = Node3D.new()
	_model.name = "Model"
	_head = null
	_button = null
	style = ToolSwing.style_for(kind)
	# Eigene Modelle des Users (M5.5b); prozedurale Werkzeuge nur als Rückfall.
	_user = null
	match kind:
		ToolSwing.Kind.SAW:
			_user = ToolModels.user_tool("saw")
			if _user != null:
				_wrap(_user, "Saw")
				ToolModels.play(_user, "Idle")
			else:
				_add_mesh(_model, ToolModels.chainsaw(), "Saw")
		ToolSwing.Kind.TABLET:
			_user = ToolModels.user_tool("tablet")
			if _user != null:
				_wrap(_user, "Tablet")
			else:
				_add_mesh(_model, ToolModels.tablet(), "Tablet")
				_button = _add_mesh(_model, ToolModels.tablet_button(), "Button")
				_button.position = TABLET_BUTTON
		_:
			_user = ToolModels.user_tool("axe", level)
			if _user != null:
				# Ganze Axt als „Kopf“: Der Gag der stumpfen Axt schlackert sie am Griff.
				_head = _wrap(_user, "Head")
			else:
				_add_mesh(_model, ToolModels.axe_handle(level), "Handle")
				_head = _add_mesh(_model, ToolModels.axe_head(level), "Head")
				_head.position = Vector3(0.0, ToolModels.HEAD_Y, 0.0)
	add_child(_model)
	_apply(ToolSwing.Pose.new(), Vector3.ZERO)


## Startet einen Schwung (Klick).
func swing() -> void:
	_swing_t = 0.0
	if kind == ToolSwing.Kind.TABLET:
		ToolModels.play(_user, "Press", true)
	if level == 0 and kind == ToolSwing.Kind.AXE:
		_wobble_t = -ToolSwing.AXE_HIT


## Setzt den Schwung auf [param t] s (Screenshots, Tests) und zeigt die Pose sofort.
func seek_swing(t: float) -> void:
	_swing_t = maxf(t, 0.0)
	_apply(ToolSwing.pose(style, _swing_t), Vector3.ZERO)


## Pose neu anwenden (z. B. nach geänderter [member view_scale]).
func refresh() -> void:
	_apply(ToolSwing.pose(style, _swing_t if _swing_t < INF else -1.0), Vector3.ZERO)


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
	if _wobble_t < INF:
		_wobble_t += delta
		if _wobble_t > 3.0:
			_wobble_t = INF
	var p: ToolSwing.Pose = ToolSwing.pose(style, _swing_t if _swing_t < INF else -1.0)
	_apply(p, ToolSwing.bob(_walk_phase, _moving, _time))
	if kind == ToolSwing.Kind.SAW:
		ToolModels.play(_user, "Cut" if is_swinging() else "Idle")


## Aktueller Ausschlag des losen Kopfes (rad), für Tests.
func wobble_angle() -> float:
	if _wobble_t == INF or _wobble_t < 0.0:
		return 0.0
	return WOBBLE_ANGLE * exp(-_wobble_t * WOBBLE_DECAY) * sin(_wobble_t * TAU * WOBBLE_HZ)


func _apply(p: ToolSwing.Pose, bob: Vector3) -> void:
	var rest_pos: Vector3 = REST_POSITION
	var rest: Vector3 = REST_ROTATION
	match kind:
		ToolSwing.Kind.SAW:
			rest_pos = SAW_POSITION
			rest = SAW_ROTATION
		ToolSwing.Kind.TABLET:
			rest_pos = TABLET_POSITION
			rest = TABLET_ROTATION
			bob *= 0.3
		_:
			pass
	position = (rest_pos + p.offset + bob) * view_scale
	# Schwung um die Querachse der Kamera, deshalb vor der Ruhedrehung anwenden.
	basis = (Basis.from_euler(p.rotation) * Basis.from_euler(rest)).scaled(Vector3.ONE * view_scale)
	if _head != null:
		_head.rotation = Vector3(0.0, 0.0, wobble_angle())
	if _button != null:
		var press: float = p.rotation.x / 0.12 if kind == ToolSwing.Kind.TABLET else 0.0
		_button.position = (
			TABLET_BUTTON - Vector3(0.0, 0.0, BUTTON_TRAVEL * clampf(press, 0.0, 1.0))
		)


## Hängt das eigene Modell [param user] unter einen Knoten [param node_name] an das Modell.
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

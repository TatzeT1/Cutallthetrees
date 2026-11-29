class_name HeldTool
extends Node3D
## Werkzeug in der Hand (Stufe 1 zu Fuß, M3 Teil C): Modell je Klick-Werkzeug
## ([ToolModels]), Schwung beim Klick und Wippen beim Gehen ([ToolSwing]). Hängt an der
## Kamera des [FirstPersonRig]; die Ruhelage liegt unten rechts im Bild, die Bildmitte
## bleibt frei.
##
## Gag der stumpfen Axt (Plan 2.2: „der Griff wackelt“): Nach jedem Schlag schlackert der
## Kopf auf dem Stiel nach (gedämpfte Schwingung).

## Ruhelage relativ zur Kamera (m bzw. rad).
const REST_POSITION: Vector3 = Vector3(0.24, -0.29, -0.55)
const REST_ROTATION: Vector3 = Vector3(0.12, 2.75, 0.32)
const SAW_POSITION: Vector3 = Vector3(0.27, -0.34, -0.72)
const SAW_ROTATION: Vector3 = Vector3(0.1, 1.78, 0.08)
## Wackeln des losen Kopfes: Ausschlag (rad), Frequenz (Hz), Abklingen (1/s).
const WOBBLE_ANGLE: float = 0.22
const WOBBLE_HZ: float = 5.5
const WOBBLE_DECAY: float = 3.2

var level: int = -1
var style: ToolSwing.Style = ToolSwing.Style.AXE

var _model: Node3D = null
var _head: MeshInstance3D = null
var _swing_t: float = INF
var _wobble_t: float = INF
var _walk_phase: float = 0.0
var _time: float = 0.0
var _moving: float = 0.0


func _init() -> void:
	name = "Tool"
	set_level(0)


## Zeigt das Werkzeug der Stufe [param p_level] (0-basiert, Index in tools aus
## balance.json; ab der vierten Stufe die Motorsäge).
func set_level(p_level: int) -> void:
	var l: int = clampi(p_level, 0, ToolModels.LEVELS - 1)
	if l == level:
		return
	level = l
	_wobble_t = INF
	if _model != null:
		remove_child(_model)
		_model.free()
	_model = Node3D.new()
	_model.name = "Model"
	_head = null
	style = ToolSwing.Style.SAW if ToolModels.is_saw(l) else ToolSwing.Style.AXE
	if style == ToolSwing.Style.SAW:
		_add_mesh(_model, ToolModels.chainsaw(), "Saw")
	else:
		_add_mesh(_model, ToolModels.axe_handle(l), "Handle")
		_head = _add_mesh(_model, ToolModels.axe_head(l), "Head")
		_head.position = Vector3(0.0, ToolModels.HEAD_Y, 0.0)
	add_child(_model)
	_apply(ToolSwing.Pose.new(), Vector3.ZERO)


## Startet einen Schwung (Klick).
func swing() -> void:
	_swing_t = 0.0
	if level == 0:
		_wobble_t = -ToolSwing.AXE_HIT


## Setzt den Schwung auf [param t] s (Screenshots, Tests) und zeigt die Pose sofort.
func seek_swing(t: float) -> void:
	_swing_t = maxf(t, 0.0)
	_apply(ToolSwing.pose(style, _swing_t), Vector3.ZERO)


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


## Aktueller Ausschlag des losen Kopfes (rad), für Tests.
func wobble_angle() -> float:
	if _wobble_t == INF or _wobble_t < 0.0:
		return 0.0
	return WOBBLE_ANGLE * exp(-_wobble_t * WOBBLE_DECAY) * sin(_wobble_t * TAU * WOBBLE_HZ)


func _apply(p: ToolSwing.Pose, bob: Vector3) -> void:
	var saw: bool = style == ToolSwing.Style.SAW
	position = (SAW_POSITION if saw else REST_POSITION) + p.offset + bob
	var rest: Vector3 = SAW_ROTATION if saw else REST_ROTATION
	# Schwung um die Querachse der Kamera, deshalb vor der Ruhedrehung anwenden.
	basis = Basis.from_euler(p.rotation) * Basis.from_euler(rest)
	if _head != null:
		_head.rotation = Vector3(0.0, 0.0, wobble_angle())


func _add_mesh(parent: Node3D, mesh: Mesh, node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

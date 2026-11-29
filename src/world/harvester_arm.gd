class_name HarvesterArm
extends Node3D
## Kranarm mit Fällkopf vor der Harvester-Kabine (M5 Teil B): das Werkzeug der Stufe 2
## ([constant ToolSwing.Kind.HARVESTER]). Hängt am Cockpitrahmen; beim Klick nickt der
## Arm zum Stamm, der Kopf rüttelt beim Sägen ([constant ToolSwing.Style.GRAPPLE]).
##
## Koordinaten der Kabine (m, Auge im Ursprung des Rahmens): Säule rechts vorn unter der
## Frontscheibe, Ausleger schräg nach vorn rechts, Fällkopf hängt rechts vor der Kabine
## knapp über dem Boden, damit die Bildmitte frei bleibt.

## Säule, Knickgelenk und Kopfaufhängung in Kabinenkoordinaten (Ruhelage).
const BASE: Vector3 = Vector3(1.35, -1.7, -1.5)
const ELBOW: Vector3 = Vector3(1.75, 0.35, -3.4)
const TIP: Vector3 = Vector3(1.65, -0.2, -5.6)

var _swing_t: float = INF
var _boom: Node3D
var _head: Node3D
var _time: float = 0.0


func _init() -> void:
	name = "HarvesterArm"
	_boom = Node3D.new()
	_boom.name = "Boom"
	_boom.position = BASE
	add_child(_boom)
	var boom_mesh: MeshInstance3D = _mesh(
		ToolModels.crane_boom(Vector3.ZERO, ELBOW - BASE, TIP - BASE), "BoomMesh"
	)
	_boom.add_child(boom_mesh)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = TIP - BASE
	_boom.add_child(_head)
	var head_mesh: MeshInstance3D = _mesh(ToolModels.harvester_head(), "HeadMesh")
	head_mesh.rotation = Vector3(0.0, deg_to_rad(-20.0), 0.0)
	_head.add_child(head_mesh)
	_apply(ToolSwing.Pose.new())


## Startet einen Schnitt (Klick).
func swing() -> void:
	_swing_t = 0.0


## true während eines Schnitts.
func is_swinging() -> bool:
	return _swing_t < ToolSwing.GRAPPLE_DURATION


## Setzt den Schnitt auf [param t] s (Screenshots, Tests) und zeigt die Pose sofort.
func seek_swing(t: float) -> void:
	_swing_t = maxf(t, 0.0)
	_apply(ToolSwing.pose(ToolSwing.Style.GRAPPLE, _swing_t))


## Bewegung weiterführen (leichtes Pendeln des Kopfes im Leerlauf).
func advance(delta: float) -> void:
	_time += delta
	if _swing_t < INF:
		_swing_t += delta
		if _swing_t >= ToolSwing.GRAPPLE_DURATION:
			_swing_t = INF
	_apply(ToolSwing.pose(ToolSwing.Style.GRAPPLE, _swing_t if _swing_t < INF else -1.0))


## Aktuelle Lage des Fällkopfs relativ zur Kabine (Tests).
func head_position() -> Vector3:
	return _boom.transform * _head.position


func _apply(p: ToolSwing.Pose) -> void:
	_boom.rotation = Vector3(p.rotation.x, 0.0, p.rotation.z)
	var idle: float = sin(_time * 1.3) * 0.04
	_head.rotation = Vector3(idle - p.rotation.x * 1.6, 0.0, idle * 0.5)
	_head.position = TIP - BASE + p.offset


func _mesh(mesh: Mesh, node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

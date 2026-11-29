class_name ChopTarget
extends Node3D
## Darstellung des Baums, an dem der Spieler gerade hackt (Konzept Freie Welt 3.2b): Der Baum
## wird im [ForestStreamer] reserviert und hier als eigenes Exemplar gezeichnet – mit
## wachsender Kerbe in Schlagrichtung, Wackeln nach jedem Hieb und vor dem letzten Hieb
## Knarzen und Neigung (Logik in [ChopState]). Fällt der Baum, übernimmt die vorhandene
## Fall-Animation ([FellingEffects]); entfernt sich der Spieler oder wechselt das Ziel, steht
## der Baum wieder normal im Wald (die Kerbe zählt dann laut [HandFelled] nicht mehr).

## Kerbe in Stammhöhe (m, mal Baumgröße) wie bei den Crews.
const NOTCH_HEIGHT: float = 0.75
## Weiter weg (m) als die Reichweite plus dieser Rand: Ziel loslassen.
const RELEASE_MARGIN: float = 3.0
## Größe der Kerbe relativ zum Stamm-Radius der Logik.
const NOTCH_SCALE: float = 1.3

var streamer: ForestStreamer
var chop: ChopState = ChopState.new()
var tree: ForestCells.TreeInfo = null
var _pivot: Node3D = null
var _notch: MeshInstance3D = null
var _axis: Vector3 = Vector3.RIGHT
var _notch_mesh: ArrayMesh = null


func _init() -> void:
	name = "ChopTarget"


## Anteil bis zum Fall (0..1) des aktuellen Ziels, 0 ohne Ziel (Fortschrittsring).
func progress() -> float:
	return chop.progress if tree != null else 0.0


## Ein Hieb auf [param t] von [param from] (lokal); danach Kerbe [param notch] bei [param tph]
## Bäumen je Schlag; [param felled] = der Baum ist gefallen. true, wenn geknarzt wird.
func on_hit(t: ForestCells.TreeInfo, from: Vector3, notch: float, tph: float, felled: bool) -> bool:
	if t == null or streamer == null:
		return false
	if felled:
		release()
		return false
	if tree == null or tree.key() != t.key():
		release()
		_hold(t)
	var base: Vector3 = _pivot.position
	var toward: Vector3 = Vector3(from.x - base.x, 0.0, from.z - base.z)
	var dir: Vector3 = toward.normalized() if toward.length_squared() > 1e-4 else Vector3.BACK
	# Die Krone neigt sich vom Spieler weg (Fallrichtung, ChopState.fall_direction).
	_axis = Vector3.UP.cross(-dir).normalized()
	var creak: bool = chop.hit(notch, tph)
	_update_notch(dir)
	return creak


## Ziel freigeben (Baum steht wieder normal im Wald).
func release() -> void:
	if tree != null and streamer != null:
		streamer.set_reserved(tree.key(), false)
	tree = null
	chop.reset()
	if _pivot != null:
		_pivot.queue_free()
		_pivot = null
		_notch = null


## Jedes Bild: Feder und Neigung; zu weit weg oder Baum weg -> loslassen.
func update(dt: float, player: Vector3, reach: float) -> void:
	if tree == null:
		return
	var base: Vector3 = _pivot.position
	var far: bool = Vector2(base.x - player.x, base.z - player.z).length() > reach + RELEASE_MARGIN
	if far or streamer.hand.is_felled(tree.key(), tree.wx, tree.wz):
		release()
		return
	chop.step(dt)
	var tilt: float = chop.tilt()
	_pivot.basis = Basis(_axis, tilt) if absf(tilt) > 1e-5 else Basis.IDENTITY


## Der Render-Ursprung wurde um [param delta] verschoben.
func shift_origin(delta: Vector3) -> void:
	if _pivot != null:
		_pivot.position -= delta


func _hold(t: ForestCells.TreeInfo) -> void:
	tree = t
	chop.reset()
	streamer.set_reserved(t.key(), true)
	_pivot = Node3D.new()
	_pivot.name = "Held"
	_pivot.position = streamer.local_of(t)
	var mmi: MultiMeshInstance3D = FellingEffects.tree_instance(
		streamer.near_mesh(t.variant), streamer.leaf_tint(t), streamer.tree_basis(t)
	)
	_pivot.add_child(mmi)
	if _notch_mesh == null:
		_notch_mesh = CrewProps.notch_mesh()
	_notch = MeshInstance3D.new()
	_notch.mesh = _notch_mesh
	_notch.material_override = ToonMesh.material()
	_notch.visible = false
	_pivot.add_child(_notch)
	add_child(_pivot)


func _update_notch(toward: Vector3) -> void:
	var s: float = tree.scale
	# Etwas größer als der Rechen-Radius: Das Nah-Modell ist am Fuß dicker (gut sichtbar).
	var r: float = ForestCells.TRUNK_RADIUS * s * NOTCH_SCALE
	_notch.visible = chop.progress > 0.01
	var yaw: float = atan2(toward.x, toward.z)
	var depth: float = lerpf(0.25, 1.0, chop.progress)
	_notch.transform = Transform3D(
		Basis(Vector3.UP, yaw).scaled(Vector3(r * 1.5, r * 1.2 * depth + 0.1, r * depth)),
		toward * r * 0.4 + Vector3.UP * NOTCH_HEIGHT * s
	)

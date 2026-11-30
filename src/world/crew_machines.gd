class_name CrewMachines
extends RefCounted
## Eigene Maschinen-Modelle der Belegschaft (M5.5b, Konzept Freie Welt 0c.5): welche Animation
## Harvester, Rückezug (Forwarder), Bulldozer und Holz-Lkw je Arbeitsschritt zeigen, der
## Rückezug als Begleiter des Harvesters und die nächsten Holz-Lkw als animierte Szenen (Räder,
## Ladung sichtbar auf dem Rückweg). Alles Darstellung; die Abläufe rechnet [CrewTask].
## Modelle: `assets/models/vehicles|machines/` (Echtmaßstab, Nase nach −Z, CC0).

const BULLDOZER: String = "res://assets/models/vehicles/bulldozer.glb"
const FORWARDER: String = "res://assets/models/vehicles/forwarder.glb"
const LOGGING_TRUCK: String = "res://assets/models/vehicles/logging_truck.glb"
## Lage des Rückezugs relativ zum Harvester (Modellraum: x seitlich, z nach hinten, m).
const FORWARDER_OFFSET: Vector3 = Vector3(-4.8, 0.0, 8.0)
## So viele Holz-Lkw (die nächsten) fahren als animierte Szene, der Rest als MultiMesh.
const TRUCK_SCENES: int = 4
## Bis zu dieser Entfernung (m) wird die Animation der Maschinen vorgespult.
const ANIM_RANGE: float = 220.0


## Animation des Harvesters je Zustand ([param cycles]: erledigte Arbeitszyklen).
static func harvester_anim(state: CrewTask.State, cycles: int) -> String:
	match state:
		CrewTask.State.WALK:
			return "Drive"
		CrewTask.State.SETUP:
			return "Reach"
		CrewTask.State.WORK:
			return "Grab" if cycles == 0 else "Cut"
		CrewTask.State.FELL:
			return "Lift"
	return "Idle"


## Rückezug neben dem Harvester: lädt, während der Harvester arbeitet, fährt mit ihm.
static func forwarder_anim(state: CrewTask.State) -> String:
	match state:
		CrewTask.State.WALK:
			return "Drive"
		CrewTask.State.WORK, CrewTask.State.FELL, CrewTask.State.SETUP:
			return "Load"
	return "Idle"


## Bulldozer: fährt, senkt das Schild, schiebt.
static func bulldozer_anim(state: CrewTask.State) -> String:
	match state:
		CrewTask.State.WALK:
			return "Drive"
		CrewTask.State.SETUP:
			return "BladeDown"
		CrewTask.State.WORK, CrewTask.State.FELL:
			return "Push"
	return "Idle"


## Hängt den Rückezug als Kind an die Harvester-Szene [param harvester] (folgt ihr starr).
## Gibt den Rückezug zurück (null, wenn das Modell fehlt).
static func attach_forwarder(harvester: Node3D) -> Node3D:
	if harvester == null:
		return null
	# Den eigenen AnimationPlayer des Harvesters zuerst merken (CrewFigures.player_of sucht
	# sonst womöglich den des Rückezugs).
	CrewFigures.player_of(harvester)
	var fw: Node3D = CrewFigures.machine(FORWARDER)
	if fw == null:
		return null
	fw.name = "Forwarder"
	fw.position = FORWARDER_OFFSET
	harvester.add_child(fw)
	harvester.set_meta("forwarder", fw)
	return fw


## Animationen von Harvester und Rückezug zum Zustand [param state] setzen und (in der Nähe)
## um [param dt] vorspulen.
static func animate_harvester(
	node: Node3D, state: CrewTask.State, cycles: int, dt: float, near: bool
) -> void:
	CrewFigures.play(node, harvester_anim(state, cycles))
	var fw: Node3D = node.get_meta("forwarder", null) as Node3D
	if fw != null:
		CrewFigures.play(fw, forwarder_anim(state))
	if near:
		CrewFigures.advance(node, dt)
		if fw != null:
			CrewFigures.advance(fw, dt)


## Animierte Holz-Lkw an der Hauptstraße (Pool fester Größe).
class Trucks:
	extends RefCounted
	var nodes: Array[Node3D] = []

	func _init(parent: Node3D) -> void:
		for i: int in TRUCK_SCENES:
			var n: Node3D = CrewFigures.machine(LOGGING_TRUCK)
			if n == null:
				return
			n.name = "TruckScene%d" % i
			n.visible = false
			CrewFigures.play(n, "Drive")
			parent.add_child(n)
			nodes.append(n)

	## Die ersten Einträge aus [param xfs] (nach Entfernung sortiert) als Szenen zeigen;
	## [param loaded]: Lkw auf dem Rückweg (Ladung „load“ sichtbar). Gibt die Zahl der
	## gezeigten Szenen zurück; die übrigen zeichnet das MultiMesh.
	func show(xfs: Array[Transform3D], loaded: Array[bool], dt: float) -> int:
		var n: int = mini(nodes.size(), xfs.size())
		for i: int in nodes.size():
			var node: Node3D = nodes[i]
			node.visible = i < n
			if i >= n:
				continue
			node.transform = xfs[i]
			var load_node: Node3D = node.find_child("load", true, false) as Node3D
			if load_node != null:
				load_node.visible = loaded[i]
			CrewFigures.advance(node, dt)
		return n

	func triangles() -> int:
		var total: int = 0
		for n: Node3D in nodes:
			if n.visible:
				total += CrewFigures.triangles(n)
		return total

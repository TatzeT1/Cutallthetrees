class_name BaseModels
extends RefCounted
## Modelle der Basis (`assets/models/base/`, Pakete A1/A3/A4): laden, mit Toon-Material versehen,
## vermessen und als Hindernis eintragen. Gemeinsame Hilfen der Stationen (Paket B9); die Modelle
## stehen mit dem Fuß auf y = 0, ihre Front zeigt nach −Z (wie das Gym-Kit).

const DIR: String = "res://assets/models/base/"
## Ab dieser Ausbaustufe gilt die Optik „Stufe 4“ (Konzernlabor); davor die der Bruchbude.
const LOOK_S4_FROM: int = 4


## Kennung der Optik zur Ausbaustufe: "s1" oder "s4".
static func look_id(stage: int) -> String:
	return "s4" if stage >= LOOK_S4_FROM else "s1"


## Modell [param model] (ohne Endung) oder null, wenn die Datei fehlt. Toon-Material steht drauf.
static func instance(model: String) -> Node3D:
	var path: String = DIR + model + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return null
	var n: Node3D = scene.instantiate() as Node3D
	if n != null:
		n.name = model
		AssetMeshes.toonify(n)
	return n


## Hüllquader aller Netze unter [param root] im Koordinatensystem von [param root] (ohne
## Transformation von [param root] selbst).
static func bounds(root: Node3D) -> AABB:
	var out: AABB = AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		var box: AABB = _rel_transform(mi, root) * mi.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## Trägt den Grundriss von [param local_box] (Koordinaten von [param node]) als Hindernis in
## [param walls] ein; [param node] liegt in Basis-Koordinaten (Position und Drehung um y).
static func add_collider(
	walls: PackedFloat32Array, node: Node3D, local_box: AABB, margin: float = 0.0
) -> void:
	var c: Vector3 = local_box.get_center() * node.scale
	var at: Vector3 = node.position + c.rotated(Vector3.UP, node.rotation.y)
	var half: Vector3 = local_box.size * node.scale.abs() * 0.5
	WallBoxes.add(walls, at.x, at.z, half.x + margin, half.z + margin, node.rotation.y)


## Abstand (m) auf dem Blickstrahl ([param from], [param dir] normiert, Basis-Koordinaten), an dem
## er [param local_box] (Koordinaten von [param node], die im Baum steht) trifft; −1 ohne Treffer
## oder über [param max_t].
static func ray_box(
	node: Node3D, local_box: AABB, from: Vector3, dir: Vector3, max_t: float
) -> float:
	var inv: Transform3D = node.global_transform.affine_inverse()
	var o: Vector3 = inv * from
	var hit: Variant = local_box.grow(0.15).intersects_ray(o, inv.basis * dir)
	if hit == null:
		return -1.0
	var t: float = (hit as Vector3).distance_to(o)
	return t if t <= max_t else -1.0


static func _rel_transform(n: Node3D, root: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var cur: Node3D = n
	while cur != null and cur != root:
		t = cur.transform * t
		cur = cur.get_parent() as Node3D
	return t


## Der erste Knoten unter [param root], dessen Name [param part] enthält (z. B. "ring_glow").
static func find_part(root: Node, part: String) -> Node3D:
	for n: Node in root.find_children("*" + part + "*", "Node3D", true, false):
		return n as Node3D
	return null

extends SceneTree
func _aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	var t: Transform3D = xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var a: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if acc.is_empty(): acc.append(a)
		else: acc[0] = (acc[0] as AABB).merge(a)
	for c: Node in n.get_children():
		_aabb(c, t, acc)
func _init() -> void:
	for p: String in ["res://assets/models/vehicles/logging_truck.glb","res://assets/models/vehicles/bulldozer.glb","res://assets/models/vehicles/forwarder.glb","res://assets/models/machines/harvester.glb","res://assets/models/factory/dock.glb"]:
		var s: PackedScene = load(p)
		var n: Node = s.instantiate()
		var acc: Array = []
		_aabb(n, Transform3D.IDENTITY, acc)
		print(p, " ", acc)
		n.free()
	quit()

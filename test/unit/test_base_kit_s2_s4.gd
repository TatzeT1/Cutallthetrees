extends GutTest
## Basis-Modul-Kit Stufen 2-4 (A3, noch nicht im Spiel verdrahtet): GLBs importieren, Knotennamen,
## Dreiecksbudget (Modul <= 300, Deko <= 400, Großobjekte <= 2500) und Raster (4 m, 3 m Wandhöhe).

const DIR: String = "res://assets/models/base/"
const MODULE_BUDGET: int = 300
const DECO_BUDGET: int = 400
const BIG_BUDGET: int = 2500
const MODULES: Array[String] = ["floor", "wall", "wall_gate", "corner", "pillar", "roof"]
const BIG: Array[String] = ["teleporter_s4", "map_table_s4", "wood_chute_s3"]
const TOL: float = 0.05


func _load(model: String) -> Node3D:
	var scene: PackedScene = load(DIR + model + ".glb") as PackedScene
	assert_not_null(scene, "%s importiert" % model)
	var node: Node3D = scene.instantiate() as Node3D
	add_child_autofree(node)
	return node


func _tris(node: Node) -> int:
	var total: int = 0
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if idx.size() > 0:
				total += int(float(idx.size()) / 3.0)
			else:
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				total += int(float(verts.size()) / 3.0)
	return total


func _aabb(node: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var b: AABB = mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _deco(stage: int) -> Array[String]:
	match stage:
		2:
			return ["dome_lamp", "grating", "pegboard", "crate"]
		3:
			return ["highbay", "railing", "cabinet"]
	return ["led_line", "plant", "console"]


func test_kit_modules_budget_and_grid() -> void:
	for stage: int in [2, 3, 4]:
		for m: String in MODULES:
			var mname: String = "base_s%d_%s" % [stage, m]
			var node: Node3D = _load(mname)
			var tris: int = _tris(node)
			assert_between(tris, 12, MODULE_BUDGET, "%s: %d Dreiecke" % [mname, tris])
			var box: AABB = _aabb(node)
			match m:
				"floor":
					assert_almost_eq(box.size.x, 4.0, TOL, mname + " 4 m breit")
					assert_almost_eq(box.size.z, 4.0, TOL, mname + " 4 m tief")
					assert_almost_eq(box.end.y, 0.0, 0.03, mname + " Oberkante y=0")
				"wall", "wall_gate":
					assert_almost_eq(box.size.x, 4.0, TOL, mname + " 4 m breit")
					assert_almost_eq(box.size.y, 3.0, 0.05, mname + " 3 m hoch")
				"corner", "pillar":
					assert_almost_eq(box.size.y, 3.0, 0.05, mname + " 3 m hoch")
				"roof":
					assert_almost_eq(box.size.x, 4.0, TOL, mname + " 4 m breit")
					assert_almost_eq(box.position.y, 3.0, 0.05, mname + " Unterkante 3 m")


func test_doors_have_leaf_and_lock_nodes() -> void:
	for stage: int in [2, 3, 4]:
		var mname: String = "room_door_s%d" % stage
		var node: Node3D = _load(mname)
		for n: String in ["door_l", "door_r", "lock", "lock_glow"]:
			assert_not_null(node.find_child(n, true, false), "%s: Knoten %s" % [mname, n])
		assert_not_null(node.find_child("price_anchor", true, false), mname + ": price_anchor")
		assert_lte(_tris(node), MODULE_BUDGET, mname + " Budget")
		var l: Node3D = node.find_child("door_l", true, false) as Node3D
		var r: Node3D = node.find_child("door_r", true, false) as Node3D
		assert_almost_eq(l.position.x, -1.2, 0.02, mname + " door_l Drehpunkt außen")
		assert_almost_eq(r.position.x, 1.2, 0.02, mname + " door_r Drehpunkt außen")


func test_glass_modules_have_glass_node() -> void:
	for m: String in ["base_s3_wall_glass", "base_s4_wall_glass", "base_s3_roof"]:
		var node: Node3D = _load(m)
		assert_not_null(node.find_child("glass", true, false), m + ": Knoten glass")
		assert_lte(_tris(node), MODULE_BUDGET, m + " Budget")


func test_deco_budget() -> void:
	for stage: int in [2, 3, 4]:
		for d: String in _deco(stage):
			var mname: String = "base_s%d_%s" % [stage, d]
			var tris: int = _tris(_load(mname))
			assert_between(tris, 12, DECO_BUDGET, "%s: %d Dreiecke" % [mname, tris])


func test_big_objects_nodes_and_budget() -> void:
	var want: Dictionary[String, Array] = {
		"teleporter_s4": ["base", "ring", "ring_glow", "pad_glow", "stand", "portal"],
		"map_table_s4": ["table", "map_surface", "holo", "map_center"],
		"wood_chute_s3": ["chute", "gate", "lamp_green", "lamp_red", "drop_point", "drop_end"],
	}
	for model: String in BIG:
		var node: Node3D = _load(model)
		var tris: int = _tris(node)
		assert_between(tris, 100, BIG_BUDGET, "%s: %d Dreiecke" % [model, tris])
		for n: String in want[model]:
			assert_not_null(node.find_child(n, true, false), "%s: Knoten %s" % [model, n])

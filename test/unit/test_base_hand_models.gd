extends GutTest
## Asset-Session A2: Hand-Stationen der Basis (basis_a2.py, assets/models/base/hand/).
## Prüft nur, dass jedes Modell lädt und die für die Minigames nötigen Knoten und Marker hat.

const DIR: String = "res://assets/models/base/hand/"
const TRI_BUDGET: int = 2000
## Modell -> Knoten (bewegliche Teile); `body`, `input_point` und `output_point` gibt es überall.
const NODES: Dictionary[String, Array] = {
	"hand_saw_bench": ["saw", "log", "planks"],
	"hand_chipper": ["crank", "chips", "bucket"],
	"hand_kiln": ["flap", "smoke", "shovel"],
	"hand_workbench": ["hammer", "chair"],
	"hand_stamp_desk": ["stamp", "in_stack", "out_stack"],
	"hand_sell_hatch": ["flap", "goods"],
	"hand_debark_bench": ["knife", "log", "bark"],
	"hand_glue_pot": ["stirrer", "steam"],
	"hand_spray_booth": ["spray", "chair"],
	"hand_press": ["press", "boards"],
	"hand_paper_sieve": ["sieve", "sheets"],
}


func _load(model: String) -> Node3D:
	var scene: PackedScene = load(DIR + model + ".glb") as PackedScene
	assert_not_null(scene, model)
	var root: Node3D = scene.instantiate() as Node3D
	add_child_autofree(root)
	return root


func _tris(root: Node3D) -> int:
	var n: int = 0
	for m: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (m as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			var idx: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			n += int(idx.size() / 3.0)
	return n


func test_models_load_with_nodes_and_markers() -> void:
	for model: String in NODES:
		var root: Node3D = _load(model)
		var names: Array = ["body", "input_point", "output_point"]
		names.append_array(NODES[model])
		for nm: String in names:
			assert_not_null(root.find_child(nm, true, false), "%s: Knoten %s" % [model, nm])
		var tris: int = _tris(root)
		assert_between(tris, 200, TRI_BUDGET, "%s: %d Dreiecke" % [model, tris])


func test_markers_sit_above_the_floor_and_the_body_stands_on_it() -> void:
	for model: String in NODES:
		var root: Node3D = _load(model)
		for nm: String in ["input_point", "output_point"]:
			var p: Node3D = root.find_child(nm, true, false) as Node3D
			assert_gt(p.global_position.y, 0.05, "%s: %s über dem Boden" % [model, nm])
		var body: MeshInstance3D = root.find_child("body", true, false) as MeshInstance3D
		var low: float = INF
		var verts: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			low = minf(low, v.y)
		assert_almost_eq(low, 0.0, 0.05, "%s: Boden bei y = 0" % model)

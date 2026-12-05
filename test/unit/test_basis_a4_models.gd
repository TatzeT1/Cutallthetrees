extends GutTest
## Basis-Umbau A4: Welt- und Basis-Modelle laden, Knoten und Marker sind da (nicht verdrahtet).

const MODELS: Dictionary[String, Array] = {
	"res://assets/models/world/world_intake.glb": [
		"hopper", "hopper_logs", "pipe_ring", "unload_point", "hopper_drop"
	],
	"res://assets/models/world/landing_pad_arrival.glb": ["ring", "pylon_lights", "spawn_point"],
	"res://assets/models/base/tool_stand_base.glb": ["vendor_point", "interact_point"],
	"res://assets/models/base/base_gym_s1_mat.glb": [],
	"res://assets/models/base/base_gym_s1_shelf.glb": [],
	"res://assets/models/base/base_gym_s1_mirror.glb": [],
	"res://assets/models/base/base_gym_s1_weights.glb": [],
	"res://assets/models/base/base_gym_s4_mat.glb": [],
	"res://assets/models/base/base_gym_s4_shelf.glb": [],
	"res://assets/models/base/base_gym_s4_posters.glb": [],
	"res://assets/models/base/base_gym_s4_dumbbells.glb": [],
}


func test_models_load_with_nodes() -> void:
	for path: String in MODELS:
		var scene: PackedScene = load(path) as PackedScene
		assert_not_null(scene, path)
		if scene == null:
			continue
		var root: Node3D = scene.instantiate() as Node3D
		add_child_autofree(root)
		for node_name: String in MODELS[path]:
			assert_not_null(root.find_child(node_name, true, false), "%s: %s" % [path, node_name])
		assert_gt(root.find_children("*", "MeshInstance3D", true, false).size(), 0, path)

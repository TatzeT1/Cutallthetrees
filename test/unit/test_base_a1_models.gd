extends GutTest
## Basis-Assets A1 (Stufe 1): alle GLBs unter assets/models/base/ laden, die Knoten für den Code
## sind da und die Kit-Module halten das 4-m-Raster (noch nicht im Spiel verdrahtet).

const DIR: String = "res://assets/models/base/"
## Modell -> Knoten, die der Code später sucht (Marker, animierte Teile, Emissionsteile).
const NODES: Dictionary = {
	"wood_chute_s1": ["chute", "lamp_glow", "drop_point", "drop_end"],
	"teleporter_s1": ["base", "ring", "ring_glow", "pad_glow", "stand", "portal"],
	"map_table_s1": ["table", "map_surface", "map_center"],
	"room_door_s1": ["door_l", "door_r", "chain_lock"],
	"base_s1_floor": ["base_s1_floor"],
	"base_s1_wall": ["base_s1_wall"],
	"base_s1_wall_gate": ["base_s1_wall_gate"],
	"base_s1_corner": ["base_s1_corner"],
	"base_s1_pillar": ["base_s1_pillar"],
	"base_s1_roof": ["base_s1_roof"],
	"base_s1_tarp": ["base_s1_tarp"],
	"base_s1_bucket": ["base_s1_bucket"],
	"base_s1_tube_light": ["housing", "light_tube"],
	"base_s1_barrel": ["base_s1_barrel"],
	"base_s1_crate": ["base_s1_crate"],
	"base_s1_pallet": ["base_s1_pallet"],
}


func _load(model: String) -> Node3D:
	var scene: PackedScene = load(DIR + model + ".glb") as PackedScene
	assert_not_null(scene, "%s lädt" % model)
	var root: Node3D = scene.instantiate() as Node3D
	add_child_autofree(root)
	return root


func _aabb(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var b: AABB = mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func test_all_models_load_with_their_nodes() -> void:
	for model: String in NODES:
		var root: Node3D = _load(model)
		for node_name: String in NODES[model]:
			assert_not_null(
				root.find_child(node_name, true, false), "%s: Knoten %s" % [model, node_name]
			)


func test_every_mesh_has_geometry() -> void:
	for model: String in NODES:
		var root: Node3D = _load(model)
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		assert_gt(meshes.size(), 0, "%s hat Meshes" % model)
		for n: Node in meshes:
			var mi: MeshInstance3D = n as MeshInstance3D
			assert_gt(mi.mesh.get_surface_count(), 0, "%s/%s hat Flächen" % [model, mi.name])


func test_kit_modules_keep_the_grid() -> void:
	for model: String in ["base_s1_floor", "base_s1_wall", "base_s1_wall_gate", "base_s1_roof"]:
		var box: AABB = _aabb(_load(model))
		assert_almost_eq(box.size.x, 4.0, 0.05, "%s Breite" % model)
	var floor_box: AABB = _aabb(_load("base_s1_floor"))
	assert_almost_eq(floor_box.size.z, 4.0, 0.05, "Boden Tiefe")
	assert_almost_eq(floor_box.position.y + floor_box.size.y, 0.0, 0.02, "Boden-Oberkante bei y=0")
	var roof: AABB = _aabb(_load("base_s1_roof"))
	assert_almost_eq(roof.size.z, 4.0, 0.05, "Dach Tiefe")
	assert_almost_eq(roof.position.y, 3.0, 0.02, "Dach beginnt auf Wandhöhe")
	for model: String in ["base_s1_wall", "base_s1_wall_gate"]:
		var wall: AABB = _aabb(_load(model))
		assert_almost_eq(wall.position.y, 0.0, 0.01, "%s steht auf dem Boden" % model)
		assert_almost_eq(wall.size.y, 3.0, 0.02, "%s Höhe 3 m" % model)
		assert_almost_eq(wall.get_center().x, 0.0, 0.01, "%s mittig auf der Zellkante" % model)


func test_door_leaves_pivot_at_the_outer_edge() -> void:
	var root: Node3D = _load("room_door_s1")
	var l: Node3D = root.find_child("door_l", true, false) as Node3D
	var r: Node3D = root.find_child("door_r", true, false) as Node3D
	assert_almost_eq(l.position.x, -1.2, 0.01, "Flügel links dreht am Rand")
	assert_almost_eq(r.position.x, 1.2, 0.01, "Flügel rechts dreht am Rand")


func test_teleporter_ring_pivots_in_the_ring_centre() -> void:
	var root: Node3D = _load("teleporter_s1")
	var ring: Node3D = root.find_child("ring", true, false) as Node3D
	var glow: Node3D = root.find_child("ring_glow", true, false) as Node3D
	var portal: Node3D = root.find_child("portal", true, false) as Node3D
	var centre: Vector3 = portal.global_position
	assert_almost_eq(ring.global_position.distance_to(centre), 0.0, 0.01, "ring = Ringmitte")
	assert_almost_eq(glow.global_position.distance_to(centre), 0.0, 0.01, "Glühring dreht mit")


func test_map_surface_is_a_uv_quad_with_its_own_material() -> void:
	var root: Node3D = _load("map_table_s1")
	var mi: MeshInstance3D = root.find_child("map_surface", true, false) as MeshInstance3D
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var umin: float = 1.0
	var umax: float = 0.0
	for uv: Vector2 in uvs:
		umin = minf(umin, uv.x)
		umax = maxf(umax, uv.x)
	assert_almost_eq(umin, 0.0, 0.001, "UV 0..1")
	assert_almost_eq(umax, 1.0, 0.001, "UV 0..1")
	var table: MeshInstance3D = root.find_child("table", true, false) as MeshInstance3D
	assert_ne(
		mi.mesh.surface_get_material(0), table.mesh.surface_get_material(0), "eigenes Material"
	)


func test_drop_point_sits_at_the_pipe_mouth() -> void:
	var root: Node3D = _load("wood_chute_s1")
	var drop: Node3D = root.find_child("drop_point", true, false) as Node3D
	var end: Node3D = root.find_child("drop_end", true, false) as Node3D
	assert_gt(drop.global_position.y, end.global_position.y + 1.0, "Mund über dem Rutschenende")
	assert_lt(drop.global_position.z, -1.0, "Mund ragt in den Raum (Godot -Z)")

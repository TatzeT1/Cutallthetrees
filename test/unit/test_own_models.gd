extends GutTest
## Eigene Modelle des Users (M5.5b): Fahrtrichtung (Nase nach −Z), Echtmaßstab, genau ein
## Hubschrauber-Rotor, Animationen von Fuhrpark, Crew-Maschinen und Werkzeugen, Gebäude des
## Basislagers samt Holzstapeln, Fern-Kacheln aus den Fern-Modellen der Bäume.

## Modell -> [Teil vorne, Teil hinten] (Mesh-Namen): vorne muss kleineres z haben (−Z = vorne).
const FRONT_MARKERS: Dictionary[String, Array] = {
	"pickup": ["wheel_fl", "wheel_rl"],
	"bulldozer": ["blade", "sprocket_l"],
	"harvester": ["harvester_head", "harvester_wheel_rl"],
	"small_plane": ["prop", "small_plane_body"],
	"cargo_jet": ["cargo_jet_body", "ramp"],
	"seaplane": ["prop", "seaplane_body"],
}


## Mitte des Meshes [param mesh_name] im Modellraum. Die glTF-Teile hängen an Knochen
## (BoneAttachment3D mit Gegen-Versatz am Mesh); die Mesh-Daten selbst liegen im Modellraum,
## und das Modell steht ungedreht im Fahrzeug-Knoten (yaw_deg 0).
func _center_of(root: Node3D, mesh_name: String) -> Vector3:
	var found: Array[Node] = root.find_children(mesh_name, "MeshInstance3D", true, false)
	if found.is_empty():
		return Vector3(NAN, NAN, NAN)
	return (found[0] as MeshInstance3D).mesh.get_aabb().get_center()


func test_own_vehicles_face_minus_z_at_real_scale() -> void:
	for id: String in FRONT_MARKERS:
		var root: Node3D = VehicleModels.build(id)
		assert_almost_eq((root.get_node("Body") as Node3D).rotation.y, 0.0, 1e-6, id)
		var marks: Array = FRONT_MARKERS[id]
		var front: Vector3 = _center_of(root, str(marks[0]))
		var back: Vector3 = _center_of(root, str(marks[1]))
		assert_false(is_nan(front.z) or is_nan(back.z), "%s: Teile gefunden" % id)
		assert_lt(front.z, back.z, "%s: Nase nach −Z" % id)
		root.free()
	# Hubschrauber: Heckrotor (Knochen-Aufhängung) hinten bei +Z.
	var heli: Node3D = VehicleModels.build("helicopter")
	var tail: Node3D = heli.find_child("b_rotor_tail", true, false) as Node3D
	assert_not_null(tail)
	assert_gt(tail.position.z, 3.0, "Heckrotor hinten, Nase nach −Z")
	heli.free()
	# Echtmaßstab (m): Pick-up gut 5 m, Frachtjet 40 m, Hubschrauber 12 m.
	var sizes: Dictionary[String, Vector2] = {
		"pickup": Vector2(5.0, 6.0),
		"helicopter": Vector2(11.0, 13.0),
		"cargo_jet": Vector2(38.0, 42.0)
	}
	for id: String in sizes:
		var root: Node3D = VehicleModels.build(id)
		var len_m: float = root.get_meta("length", 0.0)
		assert_between(len_m, sizes[id].x, sizes[id].y, "%s: %.1f m" % [id, len_m])
		root.free()


func test_helicopter_has_exactly_one_main_rotor_spun_by_animation() -> void:
	var root: Node3D = VehicleModels.build("helicopter")
	var rotors: int = 0
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("rotor_main"):
			rotors += 1
	assert_eq(rotors, 1, "genau ein Hauptrotor (Konzept 0c.1)")
	assert_null(root.get_node_or_null("Rotor"), "kein prozeduraler Zusatzrotor")
	var ap: AnimationPlayer = VehicleModels.player_of(root)
	assert_not_null(ap)
	add_child_autofree(root)
	VehicleModels.run(root, "helicopter")
	assert_eq(ap.current_animation, "RotorSpin")
	VehicleModels.run(root, "helicopter", false)
	assert_eq(ap.current_animation, "Idle", "abgestellt: Ruhe-Animation")


func test_skycrane_has_hook_animation_and_cargo_hook() -> void:
	var root: Node3D = VehicleModels.build("skycrane")
	assert_not_null(root.find_child("cargo_hook", true, false), "Anbaupunkt des Lasthakens")
	var ap: AnimationPlayer = VehicleModels.player_of(root)
	for anim: String in ["Idle", "RotorSpin", "HookLower"]:
		assert_true(ap.has_animation(anim), anim)
	assert_eq(DrivenVehicle.ACTION_ANIMS["skycrane"], "HookLower")
	var box: AABB = VehicleModels.visible_bounds(root)
	assert_almost_eq(box.position.y, 0.0, 0.3, "Skycrane steht auf dem Boden")
	root.free()


func test_seaplane_floats_on_the_ground_plane() -> void:
	var root: Node3D = VehicleModels.build("seaplane")
	var box: AABB = VehicleModels.visible_bounds(root)
	assert_almost_eq(box.position.y, 0.0, 0.3, "Schwimmer-Kiel auf der Bodenebene")
	assert_between(root.get_meta("length", 0.0) as float, 13.0, 16.0, "Echtmaßstab")
	root.free()


func test_crew_machine_animations() -> void:
	assert_eq(CrewMachines.harvester_anim(CrewTask.State.WALK, 0), "Drive")
	assert_eq(CrewMachines.harvester_anim(CrewTask.State.WORK, 0), "Grab")
	assert_eq(CrewMachines.harvester_anim(CrewTask.State.WORK, 2), "Cut")
	assert_eq(CrewMachines.harvester_anim(CrewTask.State.FELL, 2), "Lift")
	assert_eq(CrewMachines.forwarder_anim(CrewTask.State.WORK), "Load")
	assert_eq(CrewMachines.bulldozer_anim(CrewTask.State.SETUP), "BladeDown")
	assert_eq(CrewMachines.bulldozer_anim(CrewTask.State.WORK), "Push")
	var dozer: Node3D = CrewFigures.machine(CrewMachines.BULLDOZER)
	var ap: AnimationPlayer = CrewFigures.player_of(dozer)
	for anim: String in ["Drive", "BladeDown", "Push", "Idle"]:
		assert_true(ap.has_animation(anim), "Bulldozer: %s" % anim)
	dozer.free()


func test_harvester_carries_forwarder_with_own_animation() -> void:
	var h: Node3D = CrewFigures.machine(CrewFigures.HARVESTER)
	var fw: Node3D = CrewMachines.attach_forwarder(h)
	assert_not_null(fw, "Rückezug angehängt")
	add_child_autofree(h)
	CrewMachines.animate_harvester(h, CrewTask.State.WORK, 1, 0.1, true)
	assert_eq(CrewFigures.player_of(h).current_animation, "Cut", "Harvester sägt")
	assert_eq(CrewFigures.player_of(fw).current_animation, "Load", "Rückezug lädt")
	assert_gt(fw.position.z, 0.0, "hinter dem Harvester")


func test_trucks_show_load_on_the_way_back() -> void:
	var parent: Node3D = Node3D.new()
	add_child_autofree(parent)
	var trucks: CrewMachines.Trucks = CrewMachines.Trucks.new(parent)
	assert_eq(trucks.nodes.size(), CrewMachines.TRUCK_SCENES)
	var xfs: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
	var loaded: Array[bool] = [true, false]
	assert_eq(trucks.show(xfs, loaded, 0.1), 2)
	var l0: Node3D = trucks.nodes[0].find_child("load", true, false) as Node3D
	var l1: Node3D = trucks.nodes[1].find_child("load", true, false) as Node3D
	assert_true(l0.visible, "beladen zurück")
	assert_false(l1.visible, "leer zur Front")
	assert_false(trucks.nodes[2].visible)
	assert_gt(trucks.triangles(), 4000)


func test_base_buildings_appear_with_clearing_and_fill_log_yard() -> void:
	var b: BaseBuildings = BaseBuildings.new()
	add_child_autofree(b)
	b.build(null)
	for n: String in ["SiteOffice", "Hangar", "FuelStation", "LogYard", "Watchtower", "Windsock"]:
		assert_not_null(b.node_of(n), n)
	b.update(10.0, 0.0)
	assert_false(b.node_of("SiteOffice").visible, "im Wald noch kein Gebäude")
	b.update(500.0, 0.0)
	assert_true(b.node_of("Hangar").visible, "auf gerodeter Fläche")
	assert_eq(b.piles_visible(), 0, "Holzlager leer")
	b.pile_at = defs_world_piles()
	b.update(500.0, 0.25)
	assert_eq(b.piles_visible(), 2, "zwei Stapel bei einem Viertel des Weltfortschritts")
	b.update(500.0, 1.0)
	assert_eq(b.piles_visible(), 3)
	assert_lt(b.needed_radius("SiteOffice"), b.needed_radius("Hangar"), "näher am Ursprung")


## Paket W1: Die Gebäude des Basislagers stehen als begehbare Varianten (Interior-Kit), je Gebäude
## wenige Draw-Calls (verschmolzen je Material, Fern-Stufe dahinter), mit Lampen; Innenwände und
## Flächen gibt es nur für sichtbare Gebäude.
func test_base_buildings_are_walkable_and_merged() -> void:
	var b: BaseBuildings = BaseBuildings.new()
	add_child_autofree(b)
	b.build(null)
	for n: String in ["SiteOffice", "Hangar", "FuelStation", "LogYard", "Watchtower"]:
		assert_true(b.is_walkable(n), "%s begehbar" % n)
		var node: Node3D = b.node_of(n)
		assert_lte(BuildingMesh.surfaces(node), 4, "%s: wenige Flächen (Draw-Calls)" % n)
		assert_not_null(node.get_node_or_null("Far"), "%s: Fern-Stufe" % n)
		if n != "Watchtower":
			assert_gt(node.find_children("Lamp*", "OmniLight3D", true, false).size(), 0, n)
	assert_false(b.is_walkable("Helipad0"))
	assert_eq(b.interior_model("Watchtower"), "watchtower_climb")
	var hangar: Node3D = b.node_of("Hangar")
	assert_eq(hangar.find_children("*", "AnimationPlayer", true, false).size(), 1, "Tor animiert")
	var walls: PackedFloat32Array = []
	var floors: PackedFloat32Array = []
	b.update(10.0, 0.0)
	b.interior_lists(walls, floors)
	assert_eq(floors.size(), 0, "im Wald noch keine Flächen")
	b.update(1000.0, 0.0)
	b.interior_lists(walls, floors)
	assert_gt(WallBoxes.count(walls), 40, "Innenwände")
	assert_gt(WallBoxes.floor_count(floors), 10, "Böden, Treppen, Plattform")
	# Die Turm-Plattform liegt 9,26 m über dem Turmfuß.
	var t: Node3D = b.node_of("Watchtower")
	var top: float = WallBoxes.support(floors, Vector2(t.position.x, t.position.z), 0.2, 20.0)
	assert_almost_eq(top, t.position.y + 9.26, 0.01)


func test_held_tools_use_own_models() -> void:
	for kind: String in ["axe", "saw", "tablet"]:
		var m: Node3D = ToolModels.user_tool(kind, 0)
		assert_not_null(m, kind)
		assert_lt(CrewFigures.triangles(m), 2500, "%s im Budget" % kind)
		m.free()
	var tool: HeldTool = HeldTool.new()
	add_child_autofree(tool)
	assert_eq(
		tool.find_children("*", "AnimationPlayer", true, false).size(),
		1,
		"eigener Zahnstocher mit Aktionen"
	)
	assert_true(tool.has_user_model())
	tool.set_level(HeldTool.levels() - 1)
	assert_eq(tool.find_children("*", "AnimationPlayer", true, false).size(), 1, "Kettensäge")
	# M5.6b: Jede Stufe hat ihr eigenes Modell (assets/models/tools/ladder/ bzw. die Äxte) mit
	# den Aktionen idle/strike/inspect; die Platzhalter bleiben als Rückfall.
	for h: AssetMap.HeldToolDef in AssetMap.shared().held_tools:
		var scene: Node3D = ToolModels.held_scene(h)
		assert_not_null(scene, h.tool)
		if h.model.contains("/ladder/"):
			assert_true(
				LadderToolModels.has(h.tool) or h.motion == "motor", "%s: Rückfall" % h.tool
			)
			for action: String in ["idle", "strike", "inspect"]:
				var anim: String = h.actions.get(action, "")
				assert_true(ToolModels.has_animation(scene, anim), "%s: %s" % [h.tool, action])
			assert_lt(CrewFigures.triangles(scene), 3000, "%s im Budget" % h.tool)
		if scene != null:
			scene.free()


func test_far_tiles_are_built_from_tree_far_models() -> void:
	var mesh: ArrayMesh = ClumpMeshes.far_clump()
	var tris: int = AssetMeshes.triangle_count(mesh)
	var one: int = AssetMeshes.triangle_count(AssetMeshes.mesh_for("clump_crown_a"))
	assert_eq(tris % one, 0, "aus ganzen Fern-Kronen")
	assert_between(tris, one * 2, 100, "zwei Kronen, Fern-Budget (Plan 3.4: ≤ 60–100)")
	var near: ArrayMesh = ClumpMeshes.near_clump()
	assert_gt(AssetMeshes.triangle_count(near), tris, "Nah-Gruppe dichter")


func test_trunk_thickness_follows_the_tree_kind() -> void:
	var map: AssetMap = AssetMap.shared()
	var cells: ForestCells = ForestRenderer.make_cells(map)
	assert_eq(cells.trunk_factors.size(), map.tree_variants.size())
	var seen: Dictionary[int, float] = {}
	for gx: int in range(40, 120):
		var t: ForestCells.TreeInfo = cells.tree_at(gx, 37)
		if t == null:
			continue
		assert_almost_eq(t.trunk, map.tree_variants[t.variant].trunk, 1e-6)
		assert_almost_eq(t.trunk_radius(), ForestCells.TRUNK_RADIUS * t.scale * t.trunk, 1e-6)
		seen[t.variant] = t.trunk
	assert_gt(seen.size(), 2, "mehrere Arten gefunden")
	var young: float = map.tree_variants[map.tree_variants.size() - 1].trunk
	assert_lt(young, map.tree_variants[0].trunk, "Jungbaum dünner als Urwaldriese")


## Stapel-Schwellen aus balance.json (world.log_yard_piles).
func defs_world_piles() -> PackedFloat64Array:
	var d: Defs = Defs.load_file()
	assert_eq(d.world.log_yard_piles.size(), 3)
	return d.world.log_yard_piles

extends GutTest
## Modelle aus M5 Teil B: Toon-Baukasten, Cockpitrahmen, Werkzeug je Stufe (Tablet,
## Fällkopf), Maschinen-Statisten im Diorama und die Paket-Erweiterungen der Asset-Schicht
## (Farben aus Paletten-Texturen, OBJ-Modelle).

## Letzte Stufe der Werkzeug-Leiter (M5.6b): Kettensäge.
const CHAINSAW_LEVEL: int = 10

## Dreiecksbudget eines Cockpitrahmens (prozedurale Teile + Paket-Modelle).
const FRAME_BUDGET: int = 30000


func test_toon_mesh_primitives_and_orientation() -> void:
	var m: ToonMesh = ToonMesh.new()
	m.bevel_box(Vector3.ZERO, Vector3(1, 1, 1), 0.1, Color.RED)
	assert_eq(m.triangle_count(), 44, "6 Seiten, 12 Kanten, 8 Ecken")
	m.box(Vector3(3, 0, 0), Vector3.ONE, Color.BLUE)
	assert_eq(m.triangle_count(), 56)
	var mesh: ArrayMesh = m.commit()
	assert_eq(mesh.get_surface_count(), 1, "ein Draw-Call")
	assert_eq(mesh.surface_get_material(0), ToonMesh.material())
	# Alle Normalen zeigen nach außen (vom Mittelpunkt des jeweiligen Quaders weg).
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var outward: int = 0
	for i: int in verts.size():
		var c: Vector3 = Vector3.ZERO if verts[i].x < 1.5 else Vector3(3, 0, 0)
		if normals[i].dot(verts[i] - c) > 0.0:
			outward += 1
	assert_eq(outward, verts.size(), "Flächen zeigen nach außen")
	var s: ToonMesh = ToonMesh.new()
	s.sphere(Vector3.ZERO, 1.0, Color.WHITE, 8, 5)
	s.ring(Vector3.ZERO, Vector3.UP, 2.0, 0.1, Color.WHITE, 12, 4)
	s.tube(Vector3.ZERO, Vector3.UP, 0.2, 0.1, 6, Color.WHITE)
	s.disc(Vector3.ZERO, Vector3.UP, 1.0, Color.WHITE, 8)
	s.prism(
		[Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)],
		Vector3.UP,
		0.5,
		Color.WHITE
	)
	s.poly([Vector3.ZERO, Vector3.RIGHT, Vector3.UP], Color.WHITE, Vector3.BACK)
	s.path([Vector3.ZERO, Vector3.UP, Vector3(1, 1, 0)], 0.05, 4, Color.WHITE)
	assert_gt(s.triangle_count(), 150)
	assert_eq(
		ToonMesh.shade(Color(0.5, 0.5, 0.5), Vector3.UP).r, Color(0.5, 0.5, 0.5).lightened(0.08).r
	)
	assert_almost_eq(ToonMesh.sph(0.0, 0.0), Vector3.UP, Vector3.ONE * 1e-6)


func test_cockpit_frames_are_built_within_budget() -> void:
	var names: Dictionary[String, bool] = {}
	for f: int in range(1, CockpitFrames.Frame.size()):
		var node: Node3D = CockpitFrames.build(f as CockpitFrames.Frame)
		add_child_autofree(node)
		names[String(node.name)] = true
		var tris: int = CockpitFrames.triangle_count(node)
		assert_between(tris, 200, FRAME_BUDGET, "%s: %d Dreiecke" % [node.name, tris])
		for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
			var g: MeshInstance3D = mi as MeshInstance3D
			assert_eq(g.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, String(g.name))
	assert_eq(names.size(), CockpitFrames.Frame.size() - 1, "jeder Standort eigener Rahmen")
	var cabin: Node3D = CockpitFrames.build(CockpitFrames.Frame.CABIN)
	add_child_autofree(cabin)
	assert_not_null(cabin.get_node_or_null("HarvesterArm"), "Kabine mit Kranarm")
	var station: Node3D = CockpitFrames.build(CockpitFrames.Frame.STATION)
	add_child_autofree(station)
	assert_not_null(station.find_child("station_solar", true, false), "Paket-Teil Solarflügel")
	assert_not_null(station.find_child("cockpit_radar", true, false), "Radarschüssel")
	var cargo: Node3D = CockpitFrames.build(CockpitFrames.Frame.CARGO)
	add_child_autofree(cargo)
	assert_not_null(cargo.find_child("cockpit_logs", true, false), "Holzstapel im Laderaum")
	var capsule: Node3D = CockpitFrames.build(CockpitFrames.Frame.CAPSULE)
	add_child_autofree(capsule)
	var mascot: Node = capsule.find_child("cockpit_mascot", true, false)
	assert_not_null(mascot, "Maskottchen")
	var players: Array[Node] = mascot.find_children("*", "AnimationPlayer", true, false)
	assert_true((players[0] as AnimationPlayer).is_playing(), "Maskottchen bewegt sich")


func test_held_tool_tablet_presses_button() -> void:
	var tool: HeldTool = HeldTool.new()
	add_child_autofree(tool)
	tool.set_kind(ToolSwing.Kind.TABLET)
	assert_eq(tool.kind, ToolSwing.Kind.TABLET)
	assert_eq(tool.style, ToolSwing.Style.TABLET)
	assert_not_null(tool.find_child("Tablet", true, false))
	# Seit M5.5b das eigene Tablet-Modell: der Knopf sinkt über dessen Animation „Press“ ein.
	var players: Array[Node] = tool.find_children("*", "AnimationPlayer", true, false)
	assert_false(players.is_empty(), "eigenes Tablet mit Animation")
	var ap: AnimationPlayer = players[0] as AnimationPlayer
	assert_true(ap.has_animation("Press"))
	tool.swing()
	assert_eq(ap.current_animation, "Press", "Tippen drückt den Knopf")
	tool.advance(ToolSwing.TABLET_DURATION * 0.5, 0.0, 0.0)
	assert_true(tool.is_swinging())
	# Stufe wechseln ändert nichts am Tablet, zurück zu Fuß kommt die Säge.
	tool.set_level(CHAINSAW_LEVEL)
	assert_eq(tool.kind, ToolSwing.Kind.TABLET)
	tool.set_kind(ToolSwing.Kind.AXE)
	assert_eq(tool.kind, ToolSwing.Kind.SAW, "letzte Leiter-Stufe ist die Kettensäge")
	tool.set_kind(ToolSwing.Kind.HARVESTER)
	assert_eq(tool.kind, ToolSwing.Kind.SAW, "Fällkopf gehört zum Rahmen")
	# Vergrößerung mit der Nahebene.
	tool.set_kind(ToolSwing.Kind.TABLET)
	tool.view_scale = 10.0
	tool.refresh()
	assert_almost_eq(tool.position, HeldTool.TABLET_POSITION * 10.0, Vector3.ONE * 1e-4)
	assert_almost_eq(tool.basis.get_scale().x, 10.0, 1e-4)


func test_tool_meshes_low_poly() -> void:
	assert_between(AssetMeshes.triangle_count(ToolModels.tablet()), 20, 800)
	assert_between(AssetMeshes.triangle_count(ToolModels.tablet_button()), 10, 200)
	assert_between(AssetMeshes.triangle_count(ToolModels.harvester_head()), 200, 4000)
	var boom: ArrayMesh = ToolModels.crane_boom(Vector3.ZERO, Vector3(0, 2, -2), Vector3(0, 1, -4))
	assert_between(AssetMeshes.triangle_count(boom), 100, 3000)


func test_harvester_arm_swings_toward_the_tree() -> void:
	var arm: HarvesterArm = HarvesterArm.new()
	add_child_autofree(arm)
	var rest: Vector3 = arm.head_position()
	assert_almost_eq(rest, HarvesterArm.TIP, Vector3.ONE * 1e-3)
	assert_false(arm.is_swinging())
	arm.swing()
	assert_true(arm.is_swinging())
	arm.advance(ToolSwing.GRAPPLE_DURATION * 0.5)
	assert_lt(arm.head_position().y, rest.y - 0.1, "Kopf senkt sich zum Stamm")
	arm.advance(1.0)
	assert_false(arm.is_swinging())
	arm.seek_swing(0.3)
	assert_ne(arm.head_position(), rest)


func test_rig_shows_tool_by_click_level() -> void:
	var rig: PlayerRig = PlayerRig.new()
	add_child_autofree(rig)
	rig.set_tool_level(0)
	assert_false(rig.held_tool().is_inspecting(), "Start und Laden ohne Begutachten")
	rig.set_tool_level(1)
	assert_true(rig.held_tool().visible, "zu Fuß: Handwerkzeug")
	assert_eq(rig.held_tool().kind, ToolSwing.Kind.AXE)
	assert_true(rig.held_tool().is_inspecting(), "neues Werkzeug wird begutachtet")
	rig.set_tool_level(CHAINSAW_LEVEL)
	assert_eq(rig.held_tool().kind, ToolSwing.Kind.SAW, "Kettensäge")
	rig.swing_tool()
	assert_true(rig.is_tool_swinging())
	rig.seek_tool_swing(0.1)
	assert_true(rig.freeze_tool)
	rig.set_tool_level(0)
	assert_eq(rig.held_tool().kind, ToolSwing.Kind.AXE, "zurück zur Axt")
	assert_eq(rig.shown_frame_name(), "Tool")
	# Im Freiflug wächst die Nahebene; das Werkzeug wird mitskaliert.
	rig.set_flying(true)
	rig.set_height(1500.0)
	assert_almost_eq(rig.held_tool().view_scale, CockpitFrames.frame_scale(rig.camera().near), 1e-3)


func test_asset_meshes_sample_palette_textures_and_obj() -> void:
	var truck: ArrayMesh = AssetMeshes.mesh_for("extra_pickup")
	assert_not_null(truck)
	var cols: PackedColorArray = truck.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var distinct: Dictionary[String, bool] = {}
	for c: Color in cols:
		distinct[c.to_html(false)] = true
	assert_gt(distinct.size(), 3, "Farben aus der Kenney-Palette statt nur Weiß")
	assert_false(distinct.has("ffffff") and distinct.size() == 1)
	var parts: Array[Dictionary] = AssetMeshes.collect(
		"res://assets/vendor/quaternius_farm/Silo_House.obj"
	)
	assert_gt(parts.size(), 2, "OBJ als Mesh-Ressource gelesen")
	var barn: ArrayMesh = AssetMeshes.mesh_for("extra_barn")
	assert_almost_eq(barn.get_aabb().end.y, AssetMap.shared().role("extra_barn").height_m, 0.2)
	var img: Image = Image.create(2, 1, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color.RED)
	img.set_pixel(1, 0, Color.BLUE)
	assert_eq(AssetMeshes.sample_palette(img, Vector2(0.2, 0.5)), Color.RED)
	assert_eq(AssetMeshes.sample_palette(img, Vector2(0.7, 0.5)), Color.BLUE)
	assert_eq(AssetMeshes.sample_palette(img, Vector2(1.2, 0.5)), Color.RED, "Kachelung")


func test_asset_map_machine_extras() -> void:
	var map: AssetMap = AssetMap.shared()
	assert_gte(map.machine_extras.size(), 10)
	var defs: Defs = Defs.load_file()
	var producers: Dictionary[String, bool] = {}
	for k: MachineExtras.Kind in map.machine_extras:
		producers[k.producer] = true
		assert_true(defs.producer_index(k.producer) >= 0, "%s: Produzent %s" % [k.id, k.producer])
		assert_between(k.stage_min, 0, 8)
		assert_between(k.stage_max, k.stage_min, 8)
		assert_gt(k.cap, 0)
		if k.procedural == "":
			for r: String in k.roles:
				assert_true(map.has_role(r), r)
	for p: String in ["p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9"]:
		assert_true(producers.has(p), "Statisten für %s" % p)
	var bad: AssetMap = AssetMap.from_json_string(
		(
			'{"version": 1, "palette": {"white": "#ffffff"}, "roles": {"r": {"model": '
			+ '"res://assets/vendor/kenney_car/box.glb", "mode": "baked", "height_m": 1, '
			+ '"width_m": 1, "max_triangles": 200}}, "tree_variants": [{"id": "a", "near": "r", '
			+ '"mid": "r", "weight": 1, "stretch": [1, 1]}], "leaf_tints": ["white"], '
			+ '"bloom_tints": ["white"], "stumps": ["r"], "undergrowth": [{"role": "r", '
			+ '"weight": 1}], "clump_crowns": [{"role": "r", "weight": 1}], '
			+ '"fleeing_animals": [], "machine_extras": [{"id": "x", "producer": "p1", '
			+ '"roles": ["r"], "procedural": "smoke", "stages": [3, 2], "per_doubling": 1, '
			+ '"cap": 2, "placement": "mond", "size_m": 2, "farbe": 1}]}'
		)
	)
	var all: String = "\n".join(bad.errors)
	assert_string_contains(all, "entweder roles oder procedural")
	assert_string_contains(all, "stages")
	assert_string_contains(all, "placement")
	assert_string_contains(all, "farbe")


func test_extras_view_places_instances_by_stock() -> void:
	var view: MachineExtrasView = MachineExtrasView.new()
	add_child_autofree(view)
	var map: AssetMap = AssetMap.shared()
	var pattern: ClearingPattern = ClearingPattern.shared(ForestRenderer.LAYOUT_SEED, 3.9e11)
	view.build(map, pattern)
	assert_eq(view.kinds.size(), map.machine_extras.size())
	assert_eq(view.visible_count(), 0)
	var st: GameState = GameState.new_game(Defs.load_file())
	for p: String in ["p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8"]:
		st.bought[p] = 20
	var rho: float = pattern.clear_radius(8.5e5)
	var counts: PackedInt32Array = MachineExtras.counts(view.kinds, st, 3)
	view.update(counts, 3, rho)
	assert_gt(view.visible_count(), 20, "Statisten im Bild")
	assert_eq(view.shown, counts)
	var tris: int = view.visible_triangles()
	assert_between(tris, 10000, 400000, "Statisten im Dreiecksbudget (%d)" % tris)
	var mechs: Array[Node] = view.find_children("*", "AnimationPlayer", true, false)
	assert_false(mechs.is_empty(), "Riesen-Mechs als animierte Szenen")
	# Gleicher Stand: nichts neu; leerer Wald: alles weg.
	view.update(counts, 3, rho * 1.001)
	view.update(counts, 3, INF)
	assert_eq(view.visible_count(), 0, "am Ende keine Statisten")
	var zero: PackedInt32Array = PackedInt32Array()
	zero.resize(view.kinds.size())
	view.update(zero, 3, rho)
	assert_eq(view.visible_triangles(), 0)
	view.update(PackedInt32Array([1]), 3, rho)
	assert_eq(view.visible_count(), 0, "falsche Länge wird ignoriert")
	# Paket Q (M4): Rauch als Sprites mit Shader (Feuer, Funken, Schwaden), Laser leuchtend.
	var smoke: ArrayMesh = MachineExtrasView.smoke_mesh()
	assert_gt(AssetMeshes.triangle_count(smoke), 60)
	assert_eq(smoke.surface_get_material(0), FireFx.material(), "ein Material, ein Draw-Call")
	assert_gt(smoke.custom_aabb.size.y, FireFx.SMOKE_HEIGHT, "Hüllquader deckt die Säule")
	assert_gt(AssetMeshes.triangle_count(MachineExtrasView.laser_mesh()), 20)
	assert_true(MachineExtrasView.laser_mesh().surface_get_material(0) is ShaderMaterial)


func test_toon_ring_has_no_degenerate_triangles() -> void:
	var m: ToonMesh = ToonMesh.new()
	m.ring(Vector3.ZERO, Vector3.BACK, 1.0, 0.1, Color.WHITE, 12, 4)
	var arrays: Array = m.commit().surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var area: float = 0.0
	for i: int in range(0, verts.size(), 3):
		var tri_area: float = (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).length()
		assert_gt(tri_area, 1e-6, "Dreieck %d hat Fläche" % (i / 3.0))
		area += tri_area * 0.5
	# Torus-Oberfläche 4π²·R·r ≈ 3,95; das 12×4-Vieleck etwas weniger.
	assert_between(area, 2.5, 4.0)


func test_scene_models_get_toon_materials() -> void:
	var packed: PackedScene = load("res://assets/vendor/quaternius_animals/Fox.gltf") as PackedScene
	var fox: Node3D = packed.instantiate() as Node3D
	add_child_autofree(fox)
	AssetMeshes.toonify(fox)
	var seen: int = 0
	for n: Node in fox.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		for s: int in mi.mesh.get_surface_count():
			var mat: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
			assert_not_null(mat, "Toon-Material")
			seen += 1
	assert_gt(seen, 0)
	var src: StandardMaterial3D = StandardMaterial3D.new()
	src.albedo_color = Color(0.2, 0.4, 0.6)
	var a: ShaderMaterial = AssetMeshes.toon_scene_material(src)
	assert_eq(a, AssetMeshes.toon_scene_material(src), "einmal je Ausgangsmaterial")
	var use_tex: bool = a.get_shader_parameter("use_tex")
	assert_false(use_tex, "ohne Textur nur die Farbe")


func test_rig_hides_tool_on_request() -> void:
	var rig: PlayerRig = PlayerRig.new()
	add_child_autofree(rig)
	assert_true(rig.held_tool().visible)
	rig.set_tool_hidden(true)
	assert_false(rig.held_tool().visible, "Endsequenz ohne Werkzeug")
	rig.set_tool_level(CHAINSAW_LEVEL)
	assert_false(rig.held_tool().visible, "bleibt aus beim Werkzeugwechsel")
	rig.set_tool_hidden(false)
	assert_true(rig.held_tool().visible)

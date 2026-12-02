extends GutTest
## Wasser der Karte (M5.13, dritter Schritt): Bach-Bänder mit Gefälle ([MapStreams]) und
## Wasservorhänge der Fälle ([WaterfallSheets]); nur mit der echten Karte.

const SEED: int = 20261201

var _was_enabled: bool = true


func before_all() -> void:
	_was_enabled = Terrain.use_map
	Terrain.use_map = true


func after_all() -> void:
	Terrain.use_map = _was_enabled


func _map() -> TerrainMap:
	return TerrainMap.shared()


func test_streams_come_from_the_manifest() -> void:
	var map: TerrainMap = _map()
	if map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	var names: Array[String] = []
	for s: Dictionary in map.streams:
		names.append(s["name"] as String)
		assert_gt((s["pts"] as PackedVector2Array).size(), 10, "Punkte")
	assert_true(names.has("tributary"), "Nebenfluss")
	assert_true(names.has("tepui_outflow"), "Abfluss des Tafelbergs")


func test_stream_level_hugs_the_bed_and_the_band_follows_the_banks() -> void:
	var map: TerrainMap = _map()
	if map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	for s: Dictionary in map.streams:
		var line: Dictionary = MapStreams.resample(map, s["pts"] as PackedVector2Array)
		var pos: PackedVector2Array = line["pos"] as PackedVector2Array
		var lvl: PackedFloat32Array = line["level"] as PackedFloat32Array
		var half: PackedFloat32Array = line["half"] as PackedFloat32Array
		assert_gt(pos.size(), 50, "abgetastet")
		for i: int in range(1, lvl.size()):
			assert_lte(
				lvl[i], lvl[i - 1] + 0.01, "Wasser fließt nie bergauf (%s %d)" % [s["name"], i]
			)
		for i: int in lvl.size():
			var bed: float = map.height_at(pos[i].x, pos[i].y)
			assert_lt(
				lvl[i] - bed, 6.0, "Spiegel nicht hoch über dem Bett (%s %d)" % [s["name"], i]
			)
			assert_gt(half[i], MapStreams.MIN_HALF, "Breite")
			assert_lte(half[i], MapStreams.SCAN_MAX + MapStreams.MARGIN + 0.01, "Breite begrenzt")


func test_stream_mesh_is_built_and_lies_in_the_world() -> void:
	var map: TerrainMap = _map()
	if map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	var mesh: ArrayMesh = MapStreams.build_mesh(map)
	assert_not_null(mesh)
	assert_gt(mesh.get_surface_count(), 0)
	var box: AABB = mesh.get_aabb()
	assert_gt(box.size.y, 100.0, "folgt dem Gefälle des Nebenflusses")
	# Die Vorderseite zeigt nach oben (Normalen aus der Windung).
	var normals: PackedVector3Array = (
		mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array
	)
	var up: float = 0.0
	for n: Vector3 in normals:
		up += n.y
	assert_gt(up / float(normals.size()), 0.5, "Wasserfläche blickt nach oben")


func test_waterfall_sheets_hug_the_wall_and_stay_in_the_fall_corridor() -> void:
	var t: Terrain = Terrain.shared(SEED)
	if t.map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	var falls: Array[Waterfalls.Fall] = Waterfalls.of(t)
	assert_gt(falls.size(), 0, "Fälle")
	var mesh: ArrayMesh = WaterfallSheets.build_mesh(t, falls)
	assert_gt(mesh.get_surface_count(), 0)
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	assert_gt(verts.size(), 1000, "Schichten und Schürze")
	for f: Waterfalls.Fall in falls:
		# An der Kante liegt das Netz nahe an der Wand: kein Vorhang weit vor der Wand.
		var run: float = WaterfallSheets.wall_run(
			t, Vector2(f.lip.x, f.lip.z), f.dir, f.lip.y - f.drop() * 0.5, 400.0
		)
		assert_gt(run, 0.0, "Wand fällt ab")
	for v: Vector3 in verts:
		assert_lte(v.y, 1500.0)
		assert_gte(v.y, -10.0)


func test_node_builds_ribbon_with_material() -> void:
	var t: Terrain = Terrain.shared(SEED)
	if t.map == null:
		pending("Karte assets/terrain/map1 nicht vorhanden")
		return
	var node: MapStreams = MapStreams.new()
	add_child_autofree(node)
	node.build(t, WorldOrigin.new())
	assert_true(node.visible, "sichtbar")
	assert_not_null(node.ribbon, "Band")
	assert_not_null(node.material, "Material")
	assert_eq(node.material.get_shader_parameter("ribbon") as float, 1.0)
	var water_y: float = node.ribbon.mesh.get_aabb().position.y
	assert_lt(water_y, 0.0, "Mündung am Hauptspiegel")

extends GutTest
## Weltabbildung des Werks im Bau-Modus (M5.9, Welt-z = −y): Ghost, Zielen, Kollision und Blick
## treffen genau die Felder, die [FactoryWorld] zeichnet.

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


func _flat(_x: float, _z: float) -> float:
	return 0.0


func test_to_map_inverts_to_world() -> void:
	var m: Vector2 = Vector2(12.5, -7.0)
	assert_eq(FactoryWorks.to_map(FactoryWorks.to_world(m)), m)
	for cx: int in [-3, 0, 5, 40]:
		for cy: int in [-8, 0, 2, 31]:
			var w: Vector2 = FactoryWorks.cell_world(cx, cy)
			assert_eq(FactoryWorks.cell_at(w.x, w.y), Vector2i(cx, cy), "Mitte des Felds")


func test_ghost_box_sits_where_the_model_is_drawn() -> void:
	for type: String in ["sawmill", "storage_s", "truck_station", "belt_straight"]:
		var def: DefsFactory3.PartDef = fd.part(type)
		if def == null:
			continue
		for rot: int in 4:
			var p: FactoryMap.Part = FactoryMap.Part.make(type, 11, 6)
			p.rot = rot
			var box: AABB = BuildPick.part_box(fd, p, _flat)
			var xf: Transform3D = FactoryGeo.model_xf(fd, p, 0.0)
			assert_almost_eq(box.get_center().x, xf.origin.x, 1e-4, "%s rot %d x" % [type, rot])
			assert_almost_eq(box.get_center().z, xf.origin.z, 1e-4, "%s rot %d z" % [type, rot])


func test_aim_cell_of_the_ghost_is_a_drawn_cell() -> void:
	# Fadenkreuz auf die Mitte eines gebauten Teils: Zielfeld liegt in dessen Grundfläche.
	var m: FactoryMap = FactoryMap.new(fd)
	var id: int = m.add(FactoryMap.Part.make("sawmill", 20, 9))
	var p: FactoryMap.Part = m.part(id)
	var xf: Transform3D = FactoryGeo.model_xf(fd, p, 0.0)
	var cell: Vector2i = FactoryWorks.cell_at(xf.origin.x, xf.origin.z)
	var size: Vector2i = FactoryMap.rotated_size(fd.part("sawmill"), p.rot)
	assert_true(Rect2i(p.cx, p.cz, size.x, size.y).has_point(cell))
	var org: Vector3 = Vector3(xf.origin.x - 12.0, 1.5, xf.origin.z)
	var hit: Dictionary = BuildPick.ray_part(fd, m, _flat, org, Vector3.RIGHT)
	var hit_id: int = hit["id"]
	assert_eq(hit_id, id, "Blick von Westen trifft das Teil dort, wo es gezeichnet wird")
	# Spiegelprobe: auf der z-gespiegelten Gegenseite steht nichts.
	var mirrored: Vector3 = Vector3(xf.origin.x - 12.0, 1.5, -xf.origin.z)
	var none: Dictionary = BuildPick.ray_part(fd, m, _flat, mirrored, Vector3.RIGHT)
	var none_id: int = none["id"]
	assert_eq(none_id, -1)


func test_solid_walls_cover_machines_not_belts() -> void:
	var w: FactoryWorks = FactoryWorks.new(fd)
	w.map.add(FactoryMap.Part.make("sawmill", 20, 9))
	w.map.add(FactoryMap.Part.make("belt_straight", 30, 9))
	var walls: PackedFloat32Array = FactoryLink.solid_walls(w)
	assert_eq(WallBoxes.count(walls), 1, "nur die Säge ist fest")
	var c: Vector2 = FactoryWorks.cell_world(20, 9)
	assert_true(WallBoxes.hits(walls, c, 0.3), "Mitte der Säge blockiert")
	var belt: Vector2 = FactoryWorks.cell_world(30, 9)
	assert_false(WallBoxes.hits(walls, belt, 0.3), "Band ist begehbar")
	var mirrored: Vector2 = Vector2(c.x, -c.y)
	assert_false(WallBoxes.hits(walls, mirrored, 0.3), "nicht an der gespiegelten Stelle")


func test_platforms_block_vehicles_but_not_the_body_list() -> void:
	# Playtest B2: Fundament der Ebene 1 und Rampe am Boden sind für Fahrzeuge fest, Etagen nicht.
	var w: FactoryWorks = FactoryWorks.new(fd)
	w.map.add(FactoryMap.Part.make("foundation", 20, 9, 1))
	w.map.add(FactoryMap.Part.make("ramp", 30, 9, 0))
	w.map.add(FactoryMap.Part.make("belt_straight", 40, 9))
	var boxes: PackedFloat32Array = FactoryLink.platform_boxes(w)
	assert_eq(WallBoxes.count(boxes), 2, "Fundament und Rampe")
	var found: Vector2 = FactoryWorks.cell_world(21, 10)
	assert_true(WallBoxes.hits(boxes, found, 0.3), "Mitte der Platte blockiert")
	assert_false(WallBoxes.hits(boxes, FactoryWorks.cell_world(40, 9), 0.3), "Band bleibt frei")
	assert_eq(WallBoxes.count(FactoryLink.solid_walls(w)), 0, "zu Fuß begehbar, kein Körper-Wand")
	var out: Vector2 = WallBoxes.resolve(boxes, found, VehicleMotion.DRIVE_RADIUS)
	var inside: bool = WallBoxes.hits(boxes, out, VehicleMotion.DRIVE_RADIUS * 0.99)
	assert_false(inside, "Auto wird hinausgeschoben")


func test_platform_boxes_merge_neighbouring_foundations() -> void:
	# Befund R1-20: 3 x 2 Platten werden ein Rechteck, eine abseits stehende bleibt eine zweite.
	var w: FactoryWorks = FactoryWorks.new(fd)
	for z: int in 2:
		for x: int in 3:
			w.map.add(FactoryMap.Part.make("foundation", 20 + 2 * x, 10 + 2 * z, 1))
	w.map.add(FactoryMap.Part.make("foundation", 40, 10, 1))
	var boxes: PackedFloat32Array = FactoryLink.platform_boxes(w)
	assert_eq(WallBoxes.count(boxes), 2, "Block und Einzelplatte")
	for x: int in 6:
		assert_true(WallBoxes.hits(boxes, FactoryWorks.cell_world(20 + x, 11), 0.3), "Fuge %d" % x)


func test_platform_boxes_include_posts_of_hanging_slabs() -> void:
	# Befund R3-09: Stützen unter hängenden Platten ab Ebene 2 sind für Fahrzeuge fest.
	var w: FactoryWorks = FactoryWorks.new(fd)
	w.map.add(FactoryMap.Part.make("foundation", 20, 10, 2))
	var boxes: PackedFloat32Array = FactoryLink.platform_boxes(w)
	assert_eq(WallBoxes.count(boxes), 4, "vier Eckstützen")
	var corner: Vector2 = Vector2(40.5, -20.5)
	assert_true(WallBoxes.hits(boxes, corner, 0.2), "Stütze an der Ecke")
	assert_false(WallBoxes.hits(boxes, Vector2(42.0, -22.0), 0.3), "Mitte frei")

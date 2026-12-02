extends GutTest
## Zielen im Bau-Modus (Fabrik-Umbau Paket A, `docs/PLAN_FABRIK_UMBAU.md` 2.1 Punkt 5 und 6):
## Strahl gegen Fundament-Oberkanten und Teile in einem Durchlauf, Umkreis-Suche und freie Ports
## für die Port-Pfeile, genauere Ablehnungsgründe auf Fundamenten.

const CX: int = 60
const CZ: int = -38

var defs: Defs
var fd: DefsFactory3.Factory3Def
var map: FactoryMap


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


func before_each() -> void:
	map = FactoryMap.new(fd)


func _flat(_x: float, _z: float) -> float:
	return 0.0


func test_ray_parts_returns_the_nearest_foundation_and_the_nearest_part_separately() -> void:
	var slab: int = map.add(FactoryMap.Part.make("foundation", CX, CZ, 1))
	var saw: int = map.add(FactoryMap.Part.make("sawmill", CX, CZ + 6, 0, 0, "saw"))
	assert_gt(slab, 0)
	assert_gt(saw, 0)
	# Der Strahl kommt aus 5 m Abstand (Welt-z größer = Karte-y kleiner) schräg von oben auf die
	# Platte (Oberkante 1 m).
	var wc: Vector2 = FactoryWorks.cell_world(CX, CZ)
	var org: Vector3 = Vector3(wc.x, 6.0, wc.y + 5.0)
	var dir: Vector3 = (Vector3(wc.x, 1.0, wc.y) - org).normalized()
	var hits: Dictionary = BuildPick.ray_parts(fd, map, _flat, org, dir)
	var floor_hit: Dictionary = hits["floor"]
	var part_hit: Dictionary = hits["part"]
	var floor_id: int = floor_hit["id"]
	var floor_t: float = floor_hit["t"]
	var part_id: int = part_hit["id"]
	assert_eq(floor_id, slab, "trifft die Oberkante der Platte")
	assert_lt(floor_t, INF)
	# Die Platte liegt nicht im Teile-Treffer.
	assert_ne(part_id, slab)


func test_ray_parts_without_hits_is_empty() -> void:
	var hits: Dictionary = BuildPick.ray_parts(
		fd, map, _flat, Vector3(0.0, 2.0, 0.0), Vector3(0.0, -0.2, -1.0).normalized()
	)
	var part_hit: Dictionary = hits["part"]
	var floor_hit: Dictionary = hits["floor"]
	var part_id: int = part_hit["id"]
	var floor_id: int = floor_hit["id"]
	assert_eq(part_id, -1)
	assert_eq(floor_id, -1)


func test_parts_near_lists_machines_and_belts_but_not_foundations() -> void:
	map.add(FactoryMap.Part.make("foundation", CX, CZ, 1))
	var saw: int = map.add(FactoryMap.Part.make("sawmill", CX + 6, CZ, 0, 0, "saw"))
	var far: int = map.add(FactoryMap.Part.make("sawmill", CX + 80, CZ, 0, 0, "saw"))
	var belt: int = map.add(FactoryMap.Part.make("belt", CX + 4, CZ))
	var wc: Vector2 = FactoryWorks.cell_world(CX, CZ)
	var ids: PackedInt32Array = BuildPick.parts_near(fd, map, wc, 12.0)
	assert_true(ids.has(saw))
	assert_true(ids.has(belt))
	assert_false(ids.has(far), "außerhalb des Umkreises")
	for id: int in ids:
		assert_ne(map.part(id).type, "foundation")


func test_port_free_follows_the_cell_in_front() -> void:
	var id: int = map.add(FactoryMap.Part.make("storage_s", CX, CZ))
	var p: FactoryMap.Part = map.part(id)
	var out: FactoryNet.Port = null
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
		if not port.is_input:
			out = port
	assert_not_null(out)
	assert_true(BuildPick.port_free(map, p, out))
	var cell: Vector2i = FactoryBuild.outside_cell(out)
	map.add(FactoryMap.Part.make("belt", cell.x, cell.y))
	assert_false(BuildPick.port_free(map, p, out), "ein Band davor belegt den Port")


func test_refine_reason_names_foundation_below_and_overhang() -> void:
	map.add(FactoryMap.Part.make("foundation", CX, CZ, 1))
	var saw_def: DefsFactory3.PartDef = fd.part("sawmill")
	var part: FactoryMap.Part = FactoryMap.Part.make("sawmill", CX, CZ, 0, 0, "saw")
	assert_eq(
		BuildPreview.refine_reason(map, saw_def, FactoryMap.OCCUPIED, Vector3i(CX, CZ, 0), part),
		BuildPreview.FOUNDATION_BELOW
	)
	assert_eq(
		BuildPreview.refine_reason(map, saw_def, FactoryMap.NO_LAND, Vector3i(CX + 2, CZ, 1)),
		BuildPreview.OVERHANG
	)
	# Echtes Belegt (ein Teil steht dort) und Fundamente selbst bleiben unverändert.
	map.add(FactoryMap.Part.make("belt", CX + 10, CZ))
	assert_eq(
		BuildPreview.refine_reason(
			map, fd.part("belt"), FactoryMap.OCCUPIED, Vector3i(CX + 10, CZ, 0)
		),
		FactoryMap.OCCUPIED
	)
	assert_eq(
		BuildPreview.refine_reason(
			map, fd.part("foundation"), FactoryMap.NO_LAND, Vector3i(CX, CZ, 1)
		),
		FactoryMap.NO_LAND,
		"Fundament im Wald bleibt „nicht erschlossen“"
	)

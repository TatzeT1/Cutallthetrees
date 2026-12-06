extends GutTest
## Außenhaut der Basis ([FacadeBuilder].plan): deckt alle Außenkanten ab, Fenster an den Ankern,
## deterministisch nach Seed, keine Überlappung mit Türfeldern und Treppenloch, Sichtbarkeit.

const ALL: PackedStringArray = [
	"foyer", "intake", "workshop", "gym", "hall_a", "hall_b", "power", "upper"
]
const WALL_KINDS: PackedStringArray = ["wall", "window"]

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _upper() -> Rect2:
	return UpperFloor.shell(defs)


## Alle Wand- und Fenster-Platzierungen eines Raums und einer Seite.
func _on(plan: Array[Dictionary], room: String, side: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in plan:
		if p["room"] == room and p["side"] == side and WALL_KINDS.has(p["kind"] as String):
			out.append(p)
	return out


func _covers(list: Array[Dictionary], a: float) -> bool:
	for p: Dictionary in list:
		if (p["a0"] as float) - 0.01 <= a and a <= (p["a1"] as float) + 0.01:
			return true
	return false


func test_every_exterior_field_is_covered() -> void:
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, FacadeBuilder.SEED)
	var checked: int = 0
	for r: DefsBase.RoomDef in defs.base.rooms:
		if r.storey != 0 or not ALL.has(r.id):
			continue
		for f: Dictionary in FacadeBuilder.edge_fields(defs, ALL, r, _upper()):
			if f["kind"] != FacadeBuilder.KIND_EXT:
				continue
			var mid: float = ((f["a0"] as float) + (f["a1"] as float)) * 0.5
			var list: Array[Dictionary] = _on(plan, r.id, f["side"] as String)
			assert_true(_covers(list, mid), "%s %s Feld %d ohne Wand" % [r.id, f["side"], f["i"]])
			checked += 1
	assert_gt(checked, 40, "es gibt Außenfelder")


func test_door_and_slit_fields_stay_free() -> void:
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, FacadeBuilder.SEED)
	var seen_door: bool = false
	var seen_slit: bool = false
	for r: DefsBase.RoomDef in defs.base.rooms:
		if r.storey != 0 or not ALL.has(r.id):
			continue
		for f: Dictionary in FacadeBuilder.edge_fields(defs, ALL, r, _upper()):
			if f["kind"] == FacadeBuilder.KIND_EXT:
				continue
			seen_door = seen_door or f["kind"] == FacadeBuilder.KIND_DOOR
			seen_slit = seen_slit or f["kind"] == FacadeBuilder.KIND_SLIT
			var mid: float = ((f["a0"] as float) + (f["a1"] as float)) * 0.5
			assert_false(
				_covers(_on(plan, r.id, f["side"] as String), mid), "%s %s frei" % [r.id, f["side"]]
			)
	assert_true(seen_door and seen_slit, "Türfelder und Spalte kommen vor")


func test_windows_sit_at_the_window_anchors() -> void:
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, FacadeBuilder.SEED)
	var count: int = 0
	for r: DefsBase.RoomDef in defs.base.rooms:
		if r.look == "" or not ALL.has(r.id):
			continue
		var rect: Rect2 = BaseRoomsView.room_rect(r)
		for w: Dictionary in RoomProps.windows(r.look, rect, float(r.height_cm) * 0.01):
			var wins: Array[Dictionary] = []
			for p: Dictionary in _on(plan, r.id, w["wall"] as String):
				if p["kind"] == "window":
					wins.append(p)
			var lo: float = (w["mid"] as float) - (w["w"] as float) * 0.5
			var hi: float = (w["mid"] as float) + (w["w"] as float) * 0.5
			for a: float in [lo + 0.05, w["mid"] as float, hi - 0.05]:
				assert_true(_covers(wins, a), "%s Fenster %s bei %.2f" % [r.id, w["wall"], a])
			count += 1
	assert_eq(count, 5, "Flur 1, Annahme 1, Werkstatt 2, Gym 1")


func test_upper_floor_gets_glass_front_north_and_keeps_east_band_free() -> void:
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, FacadeBuilder.SEED)
	var glass: int = 0
	for p: Dictionary in plan:
		if p["m"] == FacadeBuilder.M_GLAS:
			glass += 1
			assert_eq(p["side"] as String, "N")
	assert_gt(glass, 2)
	var band: Vector2 = FacadeBuilder.UP_EAST_BAND
	for p: Dictionary in _on(plan, "upper", "E"):
		assert_false(
			(p["a1"] as float) > band.x + 0.01 and (p["a0"] as float) < band.y - 0.01,
			"Fensterband Ost und Balkontür bleiben frei"
		)


func test_plan_is_deterministic_per_seed() -> void:
	var a: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, 77)
	var b: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, 77)
	assert_eq(a.size(), b.size())
	assert_true(a == b, "gleicher Seed, gleiche Platzierungen")
	var c: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, 78)
	assert_false(a == c, "anderer Seed verteilt die Props anders")


func test_no_overlap_with_doors_or_stair_hole() -> void:
	var avoid: Array[Rect2] = []
	for d: DefsBase.DoorDef in defs.base.doors:
		for c: Vector2i in d.cells:
			avoid.append(FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1)))
	avoid.append(UpperFloor.stair_rect(defs))
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, FacadeBuilder.SEED)
	var level: float = UpperFloor.level_m(defs) - 0.01
	for p: Dictionary in plan:
		# Das Obergeschoss schwebt über den Türspalten des Erdgeschosses.
		if (p["p"] as Vector3).y >= level:
			continue
		for a: Rect2 in avoid:
			assert_false(
				a.intersects(p["foot"] as Rect2),
				"%s (%s %s) liegt auf Tür/Treppe" % [p["m"], p["room"], p["side"]]
			)


func test_roof_props_avoid_the_upper_floor() -> void:
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, ALL, FacadeBuilder.SEED)
	var roofs: int = 0
	for p: Dictionary in plan:
		if p["kind"] != "roof":
			continue
		roofs += 1
		assert_false(_upper().intersects(p["foot"] as Rect2), "Dachprop über dem Obergeschoss")
	assert_gt(roofs, 3, "Hallen tragen Klimageräte")


func test_nothing_is_built_for_locked_rooms() -> void:
	var only: PackedStringArray = ["foyer"]
	var plan: Array[Dictionary] = FacadeBuilder.plan(defs, only, FacadeBuilder.SEED)
	for p: Dictionary in plan:
		assert_eq(p["room"] as String, "foyer")
	assert_gt(plan.size(), 10)


func test_modules_exist_and_stay_within_the_triangle_budget() -> void:
	var fb: FacadeBuilder = FacadeBuilder.new()
	for m: String in FacadeBuilder.MODULES:
		var mesh: Mesh = fb.module_mesh(m)
		assert_not_null(mesh, m)
		if mesh != null:
			assert_lte(AssetMeshes.triangle_count(mesh), 400, m)
	fb.free()


func test_outside_view_only_outside_or_near_windows() -> void:
	var rects: Array[Rect2] = [Rect2(0.0, 0.0, 10.0, 10.0)]
	var windows: Array[Vector3] = [Vector3(10.0, 1.5, 5.0)]
	assert_true(FacadeBuilder.outside_view(Vector3(20.0, 1.7, 5.0), rects, windows))
	assert_false(FacadeBuilder.outside_view(Vector3(2.0, 1.7, 5.0), rects, windows))
	assert_true(FacadeBuilder.outside_view(Vector3(7.0, 1.7, 5.0), rects, windows))

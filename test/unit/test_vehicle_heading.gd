extends GutTest
## Fahrtrichtung (Konzept Freie Welt 0c.4, M5.5-Fix-Runde): Fahrzeuge fuhren rückwärts, weil die
## Paket-Modelle (Kenney, poly.pizza) ihre Front nach +Z haben. Konvention: Godot −Z = vorne;
## je Rolle in data/asset_map.json ein `yaw_deg`, das beim Backen eingerechnet wird.
## Geprüft: Bewegungsrichtung · Modell-Vorne > 0 für Lkw, Crew-Maschinen und das Rad-Fahrzeug,
## jede bewegte Rolle hat ihr yaw_deg ausdrücklich, und das Backen dreht wirklich.

## Rollen, die sich bewegen (Fuhrpark, Crew-Maschinen, Lkw/Kolonnen, Statisten mit Kurs).
const MOVING_ROLES: PackedStringArray = [
	"extra_pickup",
	"extra_flatbed",
	"extra_timber_truck",
	"extra_bulldozer",
	"extra_harvester",
	"vehicle_pickup",
	"vehicle_helicopter",
	"vehicle_small_plane",
	"vehicle_cargo_jet",
	"vehicle_space_glider",
	"vehicle_orbital_ferry",
	"crew_drone",
]


## Modell-Vorne eines Nodes/Meshes mit Kurs [param heading] (rad, wie rotation.y).
func _model_front(heading: float) -> Vector2:
	var f: Vector3 = Basis(Vector3.UP, heading) * Vector3.FORWARD
	return Vector2(f.x, f.z)


func test_every_moving_role_declares_yaw() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AssetMap.DEFAULT_PATH))
	var roles: Dictionary = raw["roles"]
	for r: String in MOVING_ROLES:
		assert_true(roles.has(r), "Rolle %s vorhanden" % r)
		if roles.has(r):
			assert_true((roles[r] as Dictionary).has("yaw_deg"), "yaw_deg für %s" % r)


func test_baking_applies_yaw() -> void:
	var map: AssetMap = AssetMap.shared()
	# Die eigenen Modelle (M5.5b) schauen schon nach −Z (yaw_deg 0); geprüft wird die Drehung an
	# einer Kopie mit 180°.
	var src: AssetMap.Role = map.role("extra_timber_truck")
	assert_not_null(src)
	assert_eq(src.yaw_deg, 0.0, "eigenes Modell: Nase schon nach −Z")
	var r: AssetMap.Role = AssetMap.Role.new()
	r.model = src.model
	r.mode = src.mode
	r.height_m = src.height_m
	r.width_m = src.width_m
	r.yaw_deg = 180.0
	var turned: AABB = AssetMeshes.build(r).get_aabb()
	var plain_role: AssetMap.Role = AssetMap.Role.new()
	plain_role.model = r.model
	plain_role.mode = r.mode
	plain_role.height_m = r.height_m
	plain_role.width_m = r.width_m
	var plain: AABB = AssetMeshes.build(plain_role).get_aabb()
	assert_almost_eq(turned.size.z, plain.size.z, 0.05, "Länge bleibt")
	# 180°: z-Ausdehnung gespiegelt.
	assert_almost_eq(turned.position.z, -plain.end.z, 0.05, "Front gespiegelt")


func test_trucks_drive_forward() -> void:
	for spoke: float in [0.0, 1.3, -2.4]:
		for phase: float in [0.0, 0.2, 0.45, 0.7, 0.95]:
			for outbound: bool in [true, false]:
				var a: Vector3 = CrewPlan.road_pose(spoke, 3000.0, 10.0, phase, outbound)
				var b: Vector3 = CrewPlan.road_pose(spoke, 3000.0, 10.2, phase, outbound)
				var v: Vector2 = Vector2(b.x - a.x, b.y - a.y)
				if v.length() < 1e-3:
					continue
				assert_gt(v.dot(_model_front(a.z)), 0.0, "Lkw %.1f/%.2f" % [spoke, phase])


func test_crew_machines_drive_forward() -> void:
	for kind: CrewPlan.Kind in [
		CrewPlan.Kind.BULLDOZER, CrewPlan.Kind.HARVESTER, CrewPlan.Kind.LABORER
	]:
		var task: CrewTask = CrewTask.new(CrewTask.params_for(kind), Vector2.ZERO)
		task.assign(1, Vector2(40.0, -25.0))
		var checked: int = 0
		for i: int in 200:
			var before: Vector2 = task.pos
			task.step(0.1, false, false, false, PackedVector3Array())
			var v: Vector2 = task.pos - before
			if v.length() > 1e-3 and i > 20:
				assert_gt(v.dot(_model_front(task.heading)), 0.0, "Kind %d Schritt %d" % [kind, i])
				checked += 1
		assert_gt(checked, 0, "Kind %d ist gefahren" % kind)


func test_player_vehicle_moves_along_model_front() -> void:
	# Fuhrpark: Das Außenmodell steht mit Basis(UP, heading) in der Welt (fleet_view).
	var defs: Defs = Defs.load_file()
	for id: String in ["pickup", "bulldozer", "harvester"]:
		var m: VehicleMotion = VehicleMotion.new(defs.get_vehicle(id))
		m.park(0.0, 0.0, 0.7)
		var intent: VehicleMotion.Intent = VehicleMotion.Intent.new()
		intent.move = Vector2(0.0, 1.0)
		intent.look_yaw = 0.7
		var before: Vector3 = m.pos
		m.step(intent, 1.5)
		var v: Vector2 = Vector2(m.pos.x - before.x, m.pos.z - before.z)
		assert_gt(v.length(), 0.5, "%s fährt" % id)
		assert_gt(v.dot(_model_front(m.heading)), 0.0, "%s fährt vorwärts" % id)

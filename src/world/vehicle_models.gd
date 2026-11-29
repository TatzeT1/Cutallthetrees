class_name VehicleModels
extends RefCounted
## Außenmodelle und Cockpitrahmen der Fahrzeuge (M5.5 Teil 3, Konzept 2.2 und 9): poly.pizza
## (Pick-up, Hubschrauber, Kleinflugzeug, Frachtjet), Kenney Space Kit (Raumgleiter,
## Orbitalfähre) und die vorhandenen Kenney-Maschinen (Bulldozer, Harvester), alle als
## verschmolzene Meshes über die Rollen in data/asset_map.json ([AssetMeshes], ein Draw-Call
## je Fahrzeug). Der Hubschrauber bekommt einen drehenden Rotor (prozedural, [ToonMesh]),
## die Propellerflugzeuge einen drehenden Propeller.
##
## Die Modelle stehen mit dem Fuß auf y = 0, mittig, Nase nach −Z (Godot-Vorwärts).

## Rolle in data/asset_map.json je Fahrzeug.
const ROLES: Dictionary[String, String] = {
	"pickup": "vehicle_pickup",
	"bulldozer": "extra_bulldozer",
	"harvester": "extra_harvester",
	"helicopter": "vehicle_helicopter",
	"small_plane": "vehicle_small_plane",
	"cargo_jet": "vehicle_cargo_jet",
	"space_glider": "vehicle_space_glider",
	"orbital_ferry": "vehicle_orbital_ferry",
}
## Drehung des Paket-Modells (Grad), damit die Nase nach −Z zeigt.
const YAW_DEG: Dictionary[String, float] = {
	"pickup": 180.0,
	"bulldozer": 180.0,
	"harvester": 180.0,
	"helicopter": 90.0,
	"small_plane": 180.0,
	"cargo_jet": 180.0,
	"space_glider": 180.0,
	"orbital_ferry": 180.0,
}
## Cockpitrahmen je Fahrzeug (Konzept 9): Kabine, Kanzel, Hochdecker, Heckrampe, Bullauge,
## Kuppel.
const FRAMES: Dictionary[String, CockpitFrames.Frame] = {
	"pickup": CockpitFrames.Frame.CABIN,
	"bulldozer": CockpitFrames.Frame.CABIN,
	"harvester": CockpitFrames.Frame.CABIN,
	"helicopter": CockpitFrames.Frame.HELICOPTER,
	"small_plane": CockpitFrames.Frame.PLANE,
	"cargo_jet": CockpitFrames.Frame.CARGO,
	"space_glider": CockpitFrames.Frame.CAPSULE,
	"orbital_ferry": CockpitFrames.Frame.STATION,
}
const ROTOR_COLOR: Color = Color(0.22, 0.24, 0.3)
const HUB_COLOR: Color = Color(0.97, 0.44, 0.36)


## Außenmodell des Fahrzeugs [param id] (Node3D mit Kind „Body“, beim Hubschrauber und den
## Propellerflugzeugen zusätzlich „Rotor“). Unbekannte IDs liefern einen leeren Knoten.
static func build(id: String) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Vehicle_%s" % id
	var mesh: ArrayMesh = AssetMeshes.mesh_for(ROLES.get(id, "") as String)
	if mesh == null:
		return root
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh
	var box: AABB = mesh.get_aabb()
	var yaw: float = deg_to_rad(YAW_DEG.get(id, 0.0) as float)
	var b: Basis = Basis(Vector3.UP, yaw)
	var center: Vector3 = b * (box.position + box.size * 0.5)
	body.transform = Transform3D(b, Vector3(-center.x, -box.position.y, -center.z))
	root.add_child(body)
	root.set_meta("length", maxf(box.size.x, box.size.z))
	root.set_meta("height", box.size.y)
	match id:
		"helicopter":
			root.add_child(_rotor("Rotor", 5.6, Vector3(0.0, box.size.y * 0.96, 0.4), Vector3.UP))
		"small_plane":
			var nose: float = -maxf(box.size.x, box.size.z) * 0.47
			root.add_child(
				_rotor("Rotor", 0.95, Vector3(0.0, box.size.y * 0.42, nose), Vector3.FORWARD)
			)
	return root


## Cockpitrahmen des Fahrzeugs [param id].
static func frame_of(id: String) -> CockpitFrames.Frame:
	return FRAMES.get(id, CockpitFrames.Frame.CABIN) as CockpitFrames.Frame


## Dreht Rotor bzw. Propeller um [param angle] (rad).
static func spin(root: Node3D, angle: float) -> void:
	var rotor: Node3D = root.get_node_or_null("Rotor") as Node3D
	if rotor != null:
		rotor.rotate_object_local(rotor.get_meta("axis", Vector3.UP) as Vector3, angle)


## Dreiecke eines Fahrzeugs (Leistungsbudget, Tests).
static func triangle_count(root: Node) -> int:
	return CockpitFrames.triangle_count(root)


## Zwei gekreuzte Blätter mit Nabe (Rotor um [param axis]).
static func _rotor(node_name: String, radius: float, at: Vector3, axis: Vector3) -> Node3D:
	var m: ToonMesh = ToonMesh.new()
	var a: Vector3 = axis.normalized()
	var side: Vector3 = Vector3.RIGHT if absf(a.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var u: Vector3 = a.cross(side).normalized()
	var v: Vector3 = a.cross(u).normalized()
	var blade: Vector3 = Vector3(radius * 2.0, radius * 0.012 + 0.04, radius * 0.07)
	m.box(Vector3.ZERO, blade, ROTOR_COLOR, Basis(u, a, v))
	m.box(Vector3.ZERO, blade, ROTOR_COLOR, Basis(v, a, -u))
	m.sphere(Vector3.ZERO, radius * 0.06 + 0.12, HUB_COLOR)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = m.commit()
	mi.position = at
	mi.set_meta("axis", a)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

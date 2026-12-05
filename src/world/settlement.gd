class_name Settlement
extends Node3D
## Vorgebaute Werkssiedlung der kompakten Welt (M5.5b Teil 3, Konzept `docs/FREIE_WELT.md` 0d,
## `docs/HOLZWIRTSCHAFT.md` 15.4): Verwaltung, Kantine, Tankstelle, Händler (noch ohne
## Funktion), Arbeiterhäuser, Wasserturm und Werbetafel aus den eigenen Modellen des Users
## (`assets/models/town/`, Echtmaßstab, CC0) an einer Hauptstraße mit Querstraße, dazu die
## Zufahrt vom Basislager, Laternen, Bänke und Mülleimer. Lage und Fläche kommen aus [Terrain]
## (eben, baumfrei: [constant Terrain.PAD_CENTER], [method Terrain.in_settlement]).
##
## Straßenkacheln, Laternen und Kleinteile sind je Modell ein MultiMesh (wenige Draw-Calls);
## die Gebäude sind eigene Knoten. Kinder tragen Weltkoordinaten; [FleetView] bzw. die Welt
## verschieben den Wurzelknoten mit dem Render-Ursprung.
##
## Seit Paket B11 (Entscheidung `docs/PLAN_BASIS.md` 7.1) ist die Siedlung nur noch Kulisse ohne
## Funktion: Die Gebäude stehen als geschlossene Hüllen (Originalmodelle, keine Innenräume, keine
## Türen); ihre Wände sperren den Weg. Einzige Ausnahme bis Paket B9 ist die Gym-Halle, die ihre
## Geräte noch in der Siedlung hat.

const DIR: String = "res://assets/models/town/"
const INTERIOR_DIR: String = "res://assets/models/interiors/"
## Straßenbreite (Kachel) und Gehweg bis zur Hausfront (m).
const ROAD: float = 8.0
const SIDEWALK: float = 4.0
const GAP: float = 5.0
## Tiefe der Grundstücke hinter dem Gehweg (m; tiefstes Gebäude 18 m), ohne Gras (Paket W).
const LOT_DEPTH: float = 19.0
## Gebäude je Straßenseite und Abschnitt (west/ost der Querstraße): Name, Modell.
const NORTH_WEST: Array[Array] = [
	["Admin", "town_admin"],
	["Canteen", "town_canteen"],
	["Gym", "gym_hall"],
]
const NORTH_EAST: Array[Array] = [["Trader", "town_trader"], ["GasStation", "town_gas_station"]]
const SOUTH_WEST: Array[Array] = [
	["HouseA1", "town_worker_house_a"],
	["HouseB1", "town_worker_house_b"],
	["HouseA2", "town_worker_house_a"],
	["HouseB2", "town_worker_house_b"],
]
const SOUTH_EAST: Array[Array] = [
	["WaterTower", "town_water_tower"],
	["HouseA3", "town_worker_house_a"],
	["HouseB3", "town_worker_house_b"],
]

var terrain: Terrain = null
## Betriebssport-Halle (M5.10 Teil B4): Geräte und Blickprüfung; null, solange das Modell fehlt.
var gym: GymHall = null
var _nodes: Dictionary[String, Node3D] = {}
## Begehbare Gebäude (nur die Gym-Halle): Name -> Modell im Interior-Kit.
var _interior: Dictionary[String, String] = {}
var _tiles: Dictionary[String, Array] = {}  # Modell -> [Transform3D, …]
var _multis: Array[MultiMeshInstance3D] = []


## Baut die Siedlung (einmalig).
func build(p_terrain: Terrain) -> void:
	terrain = p_terrain
	name = "Settlement"
	var c: Vector2 = Terrain.PAD_CENTER
	var x0: float = c.x - Terrain.PAD_HALF.x + 6.0
	var x1: float = c.x + Terrain.PAD_HALF.x - 6.0
	# Hauptstraße (Ost-West) und Querstraße (Nord-Süd), die als Zufahrt bis zum Basislager reicht.
	var x: float = x0
	while x < x1:
		var crossing: bool = absf(x - c.x) < ROAD * 0.5
		_tile("road_crossing_8m" if crossing else "road_straight_8m", x, c.y, PI * 0.5)
		x += ROAD
	var z: float = Terrain.ACCESS_FROM + ROAD * 0.5
	while z < c.y + Terrain.PAD_HALF.y - 6.0:
		if absf(z - c.y) >= ROAD * 0.5:
			_tile("road_straight_8m", c.x, z, 0.0)
		z += ROAD
	var front: float = ROAD * 0.5 + SIDEWALK
	_row(NORTH_WEST, x0, c.x - ROAD * 0.5 - GAP, c.y - front, PI)
	_row(NORTH_EAST, c.x + ROAD * 0.5 + GAP, x1, c.y - front, PI)
	_row(SOUTH_WEST, x0, c.x - ROAD * 0.5 - GAP, c.y + front, 0.0)
	_row(SOUTH_EAST, c.x + ROAD * 0.5 + GAP, x1, c.y + front, 0.0)
	# Werbetafel an der Zufahrt, Blick nach Norden zum Basislager.
	_building("Billboard", "town_billboard", c.x + 14.0, c.y - Terrain.PAD_HALF.y + 3.0, 0.0)
	# Laternen beidseits alle 24 m, Bänke und Mülleimer an der Kantine.
	x = x0
	while x < x1:
		_tile("prop_street_lamp", x, c.y - ROAD * 0.5 - 1.0, PI)
		_tile("prop_street_lamp", x + 12.0, c.y + ROAD * 0.5 + 1.0, 0.0)
		x += 24.0
	for k: int in 3:
		var bx: float = c.x - ROAD * 0.5 - GAP - 30.0 + k * 9.0
		_tile("prop_bench", bx, c.y - ROAD * 0.5 - 2.4, PI)
		_tile("prop_trash_bin", bx + 2.2, c.y - ROAD * 0.5 - 2.2, 0.0)
	for model: String in _tiles:
		_make_multi(model, _tiles[model])


## Gebäude [param node_name] (oder null).
func node_of(node_name: String) -> Node3D:
	return _nodes.get(node_name, null) as Node3D


## Alle Gebäude-Namen (Tests).
func building_names() -> PackedStringArray:
	return PackedStringArray(_nodes.keys())


## Straßenkacheln, Laternen und Kleinteile (Instanzen je Modell; Tests).
func tile_count(model: String) -> int:
	return (_tiles.get(model, []) as Array).size()


## Gebäude einer Straßenseite von [param from] bis höchstens [param to] (x), Hausfront an
## [param front_z], Drehung [param yaw] (Modell-Front −Z; π = Blick nach +z).
func _row(list: Array[Array], from: float, to: float, front_z: float, yaw: float) -> void:
	var x: float = from
	for e: Array in list:
		var n: Node3D = _load(str(e[1]))
		if n == null:
			continue
		var box: AABB = VehicleModels.visible_bounds(n)
		n.free()
		var width: float = box.size.x
		if x + width > to + 0.01:
			break
		var depth: float = box.size.z
		var cz: float = front_z + (depth * 0.5 if front_z > Terrain.PAD_CENTER.y else -depth * 0.5)
		_building(str(e[0]), str(e[1]), x + width * 0.5, cz, yaw)
		x += width + GAP


func _building(node_name: String, model: String, wx: float, wz: float, yaw: float) -> void:
	var n: Node3D = _load(model)
	if n == null:
		return
	n.name = node_name
	AssetMeshes.toonify(n)
	n.position = Vector3(wx, _y(wx, wz), wz)
	n.rotation.y = yaw
	add_child(n)
	_nodes[node_name] = n
	var open: String = _open_name(model)
	if InteriorLayout.shared().has(open):
		_interior[node_name] = open
		BuildingMesh.add_lights(n, InteriorLayout.shared().model(open).lights)
	if model == GymLayout.HALL:
		gym = GymHall.new()
		n.add_child(gym)
		gym.build(GymLayout.shared(), n)


## Name des begehbaren Modells im Interior-Kit: nur die Gym-Halle (bis B9); sonst "" (Hülle).
func _open_name(model: String) -> String:
	return model if model == GymLayout.HALL else ""


## Lädt ein Gebäude: die Gym-Halle begehbar, alle anderen als geschlossene Hülle (Original).
func _load(model: String) -> Node3D:
	var open: String = _open_name(model)
	var layout: InteriorLayout.Model = InteriorLayout.shared().model(open)
	if layout != null:
		var dir: String = layout.dir if layout.dir != "" else INTERIOR_DIR
		var far: String = dir + layout.far_file if layout.far_file != "" else ""
		var inner: AABB = InteriorLayout.shared().inner_box(open)
		var keep: PackedStringArray = PackedStringArray()
		if model == GymLayout.HALL:
			keep = GymHall.KEEP
		return BuildingMesh.instantiate(dir + layout.file, far, keep, inner)
	var path: String = DIR + model + ".glb"
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


## Wände mit Höhenangabe und begehbare Flächen der begehbaren Gebäude ([WallBoxes], Welt-x/z)
## an [param walls] und [param floors] anhängen.
func interior_lists(walls: PackedFloat32Array, floors: PackedFloat32Array) -> void:
	for node_name: String in _interior:
		var n: Node3D = _nodes[node_name]
		InteriorLayout.shared().place(
			_interior[node_name],
			n.position.x,
			n.position.y,
			n.position.z,
			n.rotation.y,
			walls,
			floors
		)


## true, wenn [param node_name] begehbar ist (Interior-Kit).
func is_walkable(node_name: String) -> bool:
	return _interior.has(node_name)


## Modell im Interior-Kit des Gebäudes [param node_name] ("" = nicht begehbar).
func interior_model(node_name: String) -> String:
	return _interior.get(node_name, "")


func _tile(model: String, wx: float, wz: float, yaw: float) -> void:
	if not _tiles.has(model):
		_tiles[model] = []
	_tiles[model].append(Transform3D(Basis(Vector3.UP, yaw), Vector3(wx, _y(wx, wz), wz)))


func _y(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0


func _make_multi(model: String, xforms: Array) -> void:
	var mesh: ArrayMesh = merged_mesh(DIR + model + ".glb")
	if mesh == null or xforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i] as Transform3D)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "Multi_" + model
	mmi.multimesh = mm
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if model.begins_with("road")
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	)
	add_child(mmi)
	_multis.append(mmi)


## Alle Flächen eines Modells als ein Mesh (Teil-Transformationen eingerechnet, Toon-Materialien).
static func merged_mesh(path: String) -> ArrayMesh:
	var parts: Array[Dictionary] = AssetMeshes.collect(path)
	if parts.is_empty():
		return null
	var out: ArrayMesh = ArrayMesh.new()
	for part: Dictionary in parts:
		var arrays: Array = (part["arrays"] as Array).duplicate()
		var xf: Transform3D = part["xform"]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in verts.size():
			verts[i] = xf * verts[i]
		arrays[Mesh.ARRAY_VERTEX] = verts
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i: int in nrm.size():
				nrm[i] = (xf.basis * nrm[i]).normalized()
			arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat: Material = part["material"]
		var std: StandardMaterial3D = mat as StandardMaterial3D
		out.surface_set_material(
			out.get_surface_count() - 1,
			AssetMeshes.toon_scene_material(std) if std != null else mat
		)
	return out

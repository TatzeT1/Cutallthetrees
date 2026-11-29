class_name FleetView
extends Node3D
## Fuhrpark in der Welt (M5.5 Teil 3, Konzept 2.2 und 2.4): abgestellte Fahrzeuge, das
## Basislager am Ursprung (Parkplatz, Flugfeld, Windsack, Schild) und das Feldbüro
## (Container, Fahne, kleines Flugfeld) an der Rodungsfront. Liest den Spielstand nur;
## Ein-/Aussteigen und Bewegung führt [GameWorld] mit [VehicleMotion].
##
## Lokale Koordinaten über den gleitenden [WorldOrigin]; die Fahrzeuge stehen auf der
## Geländehöhe ([Terrain]).

## Basislager: erster Parkplatz (Weltmeter), Abstand der Plätze, Blickrichtung der Fahrzeuge.
const BASE_PARK: Vector2 = Vector2(-16.0, 14.0)
const PARK_SPACING: float = 10.0
const PARK_HEADING: float = 0.0
## Landeplätze der Schweber (Hubschrauber, Orbitalfähre) neben dem Parkplatz.
const HELIPAD_START: Vector2 = Vector2(-66.0, 4.0)
const HELIPAD_SPACING: float = 30.0
const HELIPAD_COLOR: Color = Color(1.0, 0.8, 0.26)
## Das Basislager erscheint erst, wenn die Rodung dort angekommen ist (Rodungsradius in m):
## Parkplatz ab [constant PAD_MIN_RHO], Flugfeld ab [constant RUNWAY_MIN_RHO]. Vorher stünden
## Bäume darauf (der Wald ist eine Funktion von „gefällt“, das Lager rodet nichts).
const PAD_MIN_RHO: float = 55.0
const RUNWAY_MIN_RHO: float = 160.0
## Flugfeld am Basislager: Mitte der Bahn, Länge, Breite; gestartet wird nach −Z.
const BASE_RUNWAY: Vector2 = Vector2(62.0, -10.0)
const RUNWAY_LENGTH: float = 170.0
const RUNWAY_WIDTH: float = 18.0
const OFFICE_RUNWAY_LENGTH: float = 130.0
## Abstand (m), in dem ein Flügler am Flugfeld landen kann (Taste E).
const LANDING_RANGE: float = 900.0
const RUNWAY_COLOR: Color = Color(0.36, 0.38, 0.46)
const RUNWAY_MARK: Color = Color(0.98, 0.95, 0.86)
const PAD_COLOR: Color = Color(0.62, 0.64, 0.7)
const CONTAINER_COLOR: Color = Color(0.97, 0.56, 0.24)
const SIGN_COLOR: Color = Color(0.98, 0.93, 0.82)
const POLE_COLOR: Color = Color(0.3, 0.37, 0.56)

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null

var _nodes: Dictionary[String, Node3D] = {}
var _base_root: Node3D = null
var _office_root: Node3D = null
## Feldbüro: Weltmeter (x, z) und Richtung der Bahn (rad); NAN = keins.
var _office: Vector3 = Vector3(NAN, NAN, 0.0)


func build(p_defs: Defs, p_origin: WorldOrigin, p_terrain: Terrain) -> void:
	defs = p_defs
	origin = p_origin
	terrain = p_terrain
	_base_root = Node3D.new()
	_base_root.name = "BaseCamp"
	add_child(_base_root)
	_base_root.add_child(_runway_node(BASE_RUNWAY, 0.0, RUNWAY_LENGTH, Vector2.ZERO))
	_base_root.add_child(_pad_node())
	_base_root.add_child(_windsock(BASE_RUNWAY + Vector2(RUNWAY_WIDTH * 0.5 + 6.0, 70.0)))
	_place_root(_base_root, Vector2.ZERO)


## Teile des Basislagers je nach Rodungsradius [param rho] zeigen.
func update_base(rho: float) -> void:
	var pad: Node3D = _base_root.get_node_or_null("ParkingPad") as Node3D
	if pad != null:
		pad.visible = rho >= PAD_MIN_RHO
	for n: String in ["Runway", "Windsock"]:
		var node: Node3D = _base_root.get_node_or_null(n) as Node3D
		if node != null:
			node.visible = rho >= RUNWAY_MIN_RHO


## Stellt die besessenen Fahrzeuge an ihre Plätze; [param occupied] (das Fahrzeug des
## Spielers) bleibt unsichtbar.
func sync(state: GameState, occupied: String) -> void:
	for id: String in state.fleet_owned:
		if not _nodes.has(id):
			var n: Node3D = VehicleModels.build(id)
			add_child(n)
			_nodes[id] = n
		var node: Node3D = _nodes[id]
		node.visible = id != occupied
		var p: PackedFloat64Array = parked_or_default(state, id)
		node.position = _local(p[0], p[1])
		node.rotation = Vector3(0.0, p[2], 0.0)
	for id: String in _nodes.keys():
		if not state.fleet_owned.has(id):
			_nodes[id].queue_free()
			_nodes.erase(id)


## Abstellplatz eines Fahrzeugs (Weltmeter x, z, Kurs): gespeichert oder am Basislager.
func parked_or_default(state: GameState, id: String) -> PackedFloat64Array:
	if state.fleet_parked.has(id):
		return state.fleet_parked[id]
	return home_slot(id)


## Platz am Basislager: Flügler am Anfang der Bahn, die übrigen auf dem Parkplatz.
func home_slot(id: String) -> PackedFloat64Array:
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(id) if defs != null else null
	if v != null and v.controller == "wing":
		var start: Vector2 = BASE_RUNWAY + Vector2(0.0, RUNWAY_LENGTH * 0.42)
		return PackedFloat64Array([start.x, start.y, 0.0])
	var hover: bool = v != null and v.controller == "hover"
	var i: int = 0
	if defs != null:
		for d: DefsVehicles.VehicleDef in defs.vehicles:
			if d.id == id:
				break
			if (d.controller == "hover") == hover and d.controller != "wing":
				i += 1
	if hover:
		var hp: Vector2 = HELIPAD_START + Vector2(-HELIPAD_SPACING * float(i), 0.0)
		return PackedFloat64Array([hp.x, hp.y, PARK_HEADING])
	var p: Vector2 = (
		BASE_PARK + Vector2(-PARK_SPACING * float(i % 3), PARK_SPACING * float(floori(i / 3.0)))
	)
	return PackedFloat64Array([p.x, p.y, PARK_HEADING])


## Außenmodell eines Fahrzeugs (oder null).
func node_of(id: String) -> Node3D:
	return _nodes.get(id, null)


## Das nächste sichtbare Fahrzeug innerhalb [param max_dist] m um [param local_pos] ("" =
## keins). Gemessen wird bis zum Rand des Modells (halbe Länge).
func nearest_vehicle(local_pos: Vector3, max_dist: float) -> String:
	var best: String = ""
	var best_d: float = INF
	for id: String in _nodes:
		var n: Node3D = _nodes[id]
		if not n.visible:
			continue
		var half: float = (n.get_meta("length", 4.0) as float) * 0.5
		var d: float = Vector2(n.position.x - local_pos.x, n.position.z - local_pos.z).length()
		d = maxf(d - half, 0.0)
		if d <= max_dist and d < best_d:
			best_d = d
			best = id
	return best


## Feldbüro an die Weltkoordinate [param at] mit Bahnrichtung [param heading] (rad) stellen
## (bzw. entfernen, wenn [param at] NAN ist).
func set_office(at: Vector2, heading: float) -> void:
	if is_nan(at.x):
		if _office_root != null:
			_office_root.queue_free()
			_office_root = null
		_office = Vector3(NAN, NAN, 0.0)
		return
	if not is_nan(_office.x) and Vector2(_office.x, _office.y).distance_to(at) < 1.0:
		return
	_office = Vector3(at.x, at.y, heading)
	if _office_root != null:
		_office_root.queue_free()
	_office_root = Node3D.new()
	_office_root.name = "FieldOffice"
	add_child(_office_root)
	_office_root.add_child(_office_node(at, heading))
	_place_root(_office_root, at)


## Feldbüro (Weltmeter x, z; NAN = keins).
func office_position() -> Vector2:
	return Vector2(_office.x, _office.y)


## Flugfelder: [x, z, Kurs] des Startplatzes je Flugfeld (Basislager, ggf. Feldbüro).
func airfields() -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = [home_slot("small_plane")]
	if not is_nan(_office.x):
		var dir: Vector2 = Vector2(-sin(_office.z), -cos(_office.z))
		var start: Vector2 = _office_runway_center() - dir * OFFICE_RUNWAY_LENGTH * 0.42
		out.append(PackedFloat64Array([start.x, start.y, _office.z]))
	return out


## Nächstes Flugfeld zu (wx, wz): [x, z, Kurs, Abstand].
func nearest_airfield(wx: float, wz: float) -> PackedFloat64Array:
	var best: PackedFloat64Array = PackedFloat64Array()
	var best_d: float = INF
	for a: PackedFloat64Array in airfields():
		var d: float = Vector2(a[0] - wx, a[1] - wz).length()
		if d < best_d:
			best_d = d
			best = PackedFloat64Array([a[0], a[1], a[2], d])
	return best


## Der Render-Ursprung wurde verlagert (der neue gilt schon): alles um −[param delta].
func shift_origin(delta: Vector3) -> void:
	for n: Node3D in _nodes.values():
		n.position -= delta
	_place_root(_base_root, Vector2.ZERO)
	if _office_root != null:
		_place_root(_office_root, Vector2(_office.x, _office.y))


## Rotor und Propeller abgestellter Fahrzeuge stehen still; das eigene Fahrzeug ist
## unsichtbar (Cockpit). Für Screenshots von außen dreht [method spin_all] die Rotoren.
func spin_all(angle: float) -> void:
	for n: Node3D in _nodes.values():
		VehicleModels.spin(n, angle)


func _local(wx: float, wz: float) -> Vector3:
	var y: float = terrain.height(wx, wz) if terrain != null else 0.0
	return origin.to_local(wx, y, wz)


## Wurzel-Knoten mit Weltursprung (0, 0): Kinder tragen Weltkoordinaten relativ dazu.
func _place_root(root: Node3D, world: Vector2) -> void:
	if root == null:
		return
	root.position = origin.to_local(world.x, 0.0, world.y)


func _office_runway_center() -> Vector2:
	var dir: Vector2 = Vector2(-sin(_office.z), -cos(_office.z))
	var side: Vector2 = Vector2(dir.y, -dir.x)
	return Vector2(_office.x, _office.y) + side * 26.0


## Bahn (Weltmitte [param center], Richtung [param heading], Länge [param length]); folgt
## dem Gelände in Abschnitten von 10 m. Eckpunkte relativ zum Weltpunkt [param ref].
func _runway_node(center: Vector2, heading: float, length: float, ref: Vector2) -> MeshInstance3D:
	var m: ToonMesh = ToonMesh.new()
	var dir: Vector2 = Vector2(-sin(heading), -cos(heading))
	var side: Vector2 = Vector2(dir.y, -dir.x)
	var n: int = maxi(ceili(length / 10.0), 1)
	for i: int in n:
		var a: Vector2 = center + dir * (-length * 0.5 + length * float(i) / n)
		var b: Vector2 = center + dir * (-length * 0.5 + length * float(i + 1) / n)
		var hw: float = RUNWAY_WIDTH * 0.5
		m.quad(
			_v(a - side * hw, 0.06, ref),
			_v(a + side * hw, 0.06, ref),
			_v(b + side * hw, 0.06, ref),
			_v(b - side * hw, 0.06, ref),
			RUNWAY_COLOR,
			Vector3.UP
		)
		if i % 2 == 0:
			var ma: Vector2 = a + dir * 1.5
			var mb: Vector2 = b - dir * 1.5
			m.quad(
				_v(ma - side * 0.45, 0.09, ref),
				_v(ma + side * 0.45, 0.09, ref),
				_v(mb + side * 0.45, 0.09, ref),
				_v(mb - side * 0.45, 0.09, ref),
				RUNWAY_MARK,
				Vector3.UP
			)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Runway"
	mi.mesh = m.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Parkplatz am Basislager mit Markierungen und einem Schild.
func _pad_node() -> MeshInstance3D:
	var m: ToonMesh = ToonMesh.new()
	var c: Vector2 = BASE_PARK + Vector2(-PARK_SPACING, PARK_SPACING * 0.5)
	var size: Vector2 = Vector2(PARK_SPACING * 3.4, PARK_SPACING * 2.6)
	m.box(_v(c, 0.03), Vector3(size.x, 0.06, size.y), PAD_COLOR)
	for i: int in 4:
		var x: float = c.x - size.x * 0.5 + PARK_SPACING * (float(i) + 0.2)
		m.box(_v(Vector2(x, c.y), 0.07), Vector3(0.3, 0.02, size.y * 0.8), RUNWAY_MARK)
	for k: int in 2:
		var hp: Vector2 = HELIPAD_START + Vector2(-HELIPAD_SPACING * float(k), 0.0)
		m.box(_v(hp, 0.03), Vector3(22.0, 0.06, 22.0), PAD_COLOR)
		m.ring(_v(hp, 0.0), Vector3.UP, 8.0, 0.35, HELIPAD_COLOR, 32, 4)
		m.box(_v(hp + Vector2(-2.2, 0.0), 0.09), Vector3(0.9, 0.02, 6.0), RUNWAY_MARK)
		m.box(_v(hp + Vector2(2.2, 0.0), 0.09), Vector3(0.9, 0.02, 6.0), RUNWAY_MARK)
		m.box(_v(hp, 0.09), Vector3(4.4, 0.02, 0.9), RUNWAY_MARK)
	var sign_at: Vector2 = c + Vector2(size.x * 0.5 + 2.0, -size.y * 0.5)
	m.tube(_v(sign_at, 0.0), _v(sign_at, 2.6), 0.08, 0.08, 6, POLE_COLOR)
	m.bevel_box(_v(sign_at, 2.9), Vector3(2.6, 1.0, 0.16), 0.08, SIGN_COLOR)
	m.box(_v(sign_at, 2.9) + Vector3(0.0, 0.0, 0.09), Vector3(2.1, 0.18, 0.02), CONTAINER_COLOR)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ParkingPad"
	mi.mesh = m.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Windsack am Flugfeld (Mast mit rot-weißem Schlauch).
func _windsock(at: Vector2) -> MeshInstance3D:
	var m: ToonMesh = ToonMesh.new()
	var base: Vector3 = _v(at, 0.0)
	m.tube(base, base + Vector3(0.0, 6.0, 0.0), 0.09, 0.07, 6, POLE_COLOR)
	for i: int in 4:
		var col: Color = Color(0.97, 0.44, 0.36) if i % 2 == 0 else RUNWAY_MARK
		var a: Vector3 = base + Vector3(0.2 + 0.7 * i, 5.8 - 0.08 * i, 0.0)
		m.tube(a, a + Vector3(0.7, -0.08, 0.0), 0.42 - 0.06 * i, 0.36 - 0.06 * i, 8, col)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Windsock"
	mi.mesh = m.commit()
	return mi


## Feldbüro: Container mit Fenster und Fahne, daneben eine kleine Bahn.
func _office_node(at: Vector2, heading: float) -> Node3D:
	var root: Node3D = Node3D.new()
	var m: ToonMesh = ToonMesh.new()
	var b: Basis = Basis(Vector3.UP, heading)
	var base: Vector3 = _v(at, 0.0, at)
	m.bevel_box(base + Vector3(0.0, 1.35, 0.0), Vector3(6.1, 2.6, 2.45), 0.12, CONTAINER_COLOR, b)
	m.box(base + b * Vector3(0.0, 1.6, 1.25), Vector3(2.2, 0.9, 0.05), Color(0.6, 0.9, 0.95), b)
	var pole: Vector3 = base + b * Vector3(3.8, 0.0, 0.0)
	m.tube(pole, pole + Vector3(0.0, 6.5, 0.0), 0.07, 0.06, 6, POLE_COLOR)
	m.box(pole + b * Vector3(0.75, 6.0, 0.0), Vector3(1.5, 0.9, 0.04), SIGN_COLOR, b)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Container"
	mi.mesh = m.commit()
	root.add_child(mi)
	_office = Vector3(at.x, at.y, heading)
	root.add_child(_runway_node(_office_runway_center(), heading, OFFICE_RUNWAY_LENGTH, at))
	return root


## Weltpunkt (x, z) auf der Geländehöhe plus [param lift], relativ zum Weltpunkt
## [param ref] (y bleibt absolut).
func _v(p: Vector2, lift: float, ref: Vector2 = Vector2.ZERO) -> Vector3:
	var y: float = terrain.height(p.x, p.y) if terrain != null else 0.0
	return Vector3(p.x - ref.x, y + lift, p.y - ref.y)

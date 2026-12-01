class_name FleetView
extends Node3D
## Fuhrpark in der Welt (M5.5 Teil 3, Konzept 2.2 und 2.4): abgestellte Fahrzeuge, das
## Basislager am Ursprung (Parkplatz, Flugfeld, Schild; seit M5.5b die Gebäude-Modelle aus
## [BaseBuildings] samt Landeplätzen und Windsack) und das Feldbüro
## (Container, Fahne, kleines Flugfeld) an der Rodungsfront. Liest den Spielstand nur;
## Ein-/Aussteigen und Bewegung führt [GameWorld] mit [VehicleMotion]. Seit M5.6 zeigt die
## Ansicht alle Fahrzeug-Instanzen ([VehicleInstance], eine je Spieler und Modell); die
## Abfragen nach Modell-ID meinen die Instanzen des eigenen Spielers.
##
## Lokale Koordinaten über den gleitenden [WorldOrigin]; die Fahrzeuge stehen auf der
## Geländehöhe ([Terrain]).

## Basislager: erster Parkplatz (Weltmeter), Abstand der Plätze, Blickrichtung der Fahrzeuge.
## (Die Heimatplätze rechnet seit M5.6 der Core, [method Fleet.home_slot].)
const BASE_PARK: Vector2 = Fleet.BASE_PARK
const PARK_SPACING: float = Fleet.PARK_SPACING
## Das Basislager erscheint erst, wenn die Rodung dort angekommen ist (Rodungsradius in m):
## Parkplatz ab [constant PAD_MIN_RHO], Flugfeld ab [constant RUNWAY_MIN_RHO]. Vorher stünden
## Bäume darauf (der Wald ist eine Funktion von „gefällt“, das Lager rodet nichts).
const PAD_MIN_RHO: float = 55.0
const RUNWAY_MIN_RHO: float = 400.0
## Flugfeld am Basislager: Mitte der Bahn, Länge, Breite; gestartet wird nach Westen (−X,
## [constant Fleet.RUNWAY_HEADING]).
const BASE_RUNWAY: Vector2 = Fleet.BASE_RUNWAY
const RUNWAY_LENGTH: float = Fleet.RUNWAY_LENGTH
const RUNWAY_WIDTH: float = Fleet.RUNWAY_HALF_WIDTH * 2.0
const OFFICE_RUNWAY_LENGTH: float = 130.0
## Abstand (m), in dem ein Flügler am Flugfeld landen kann (Taste E).
const LANDING_RANGE: float = 900.0
const RUNWAY_COLOR: Color = Color(0.36, 0.38, 0.46)
const RUNWAY_MARK: Color = Color(0.98, 0.95, 0.86)
const PAD_COLOR: Color = Color(0.62, 0.64, 0.7)
const CONTAINER_COLOR: Color = Color(0.97, 0.56, 0.24)
const SIGN_COLOR: Color = Color(0.98, 0.93, 0.82)
const POLE_COLOR: Color = Color(0.3, 0.37, 0.56)
## Nach dem Aussteigen bzw. bei der Lieferung laufen Räder, Rotoren und Propeller so lange
## aus (s), dann die Ruhe-Animation ([method pulse]).
const SPIN_DOWN_S: float = 4.0
## Pick-up-Pritsche (M5.7 Teil 2): Ladefläche im Modell (Boden y, Mitte z), Stämme je Lage,
## Abstand quer und Lagenhöhe, Größe der Stämme.
const BED_FLOOR: float = 1.0
const BED_CENTER_Z: float = 1.55
const BED_PER_LAYER: int = 4
const BED_SPACING: float = 0.4
const BED_LAYER: float = 0.3
const BED_LOG_SCALE: float = 0.7
## Ohne Kollision (flach bzw. dünn): Landeplätze, Windsack (M5.7 Teil 2).
const NO_WALLS: PackedStringArray = ["Helipad0", "Helipad1", "Windsock"]

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null

## Gebäude des Basislagers (eigene Modelle, M5.5b).
var buildings: BaseBuildings = null
## Werkssiedlung (M5.5b Teil 3).
var settlement: Settlement = null

## Außenmodelle je Instanz-ID.
var _nodes: Dictionary[String, Node3D] = {}
## Spieler, dessen Instanzen die Abfragen nach Modell-ID meinen (der eigene).
var _player: String = PlayerState.DEFAULT_ID
var _base_root: Node3D = null
var _office_root: Node3D = null
## Feldbüro: Weltmeter (x, z) und Richtung der Bahn (rad); NAN = keins.
var _office: Vector3 = Vector3(NAN, NAN, 0.0)
## Zwischenspeicher der Innenwände und Flächen (Weltkoordinaten) für [method player_lists].
var _interior_key: String = "-"
var _interior_walls: PackedFloat32Array = []
var _interior_floors: PackedFloat32Array = []
## Instanz-ID -> Restzeit (s) der Bewegungs-Animation nach [method pulse].
var _running: Dictionary[String, float] = {}


func build(p_defs: Defs, p_origin: WorldOrigin, p_terrain: Terrain) -> void:
	defs = p_defs
	origin = p_origin
	terrain = p_terrain
	_base_root = Node3D.new()
	_base_root.name = "BaseCamp"
	add_child(_base_root)
	_base_root.add_child(
		_runway_node(BASE_RUNWAY, Fleet.RUNWAY_HEADING, RUNWAY_LENGTH, Vector2.ZERO)
	)
	_base_root.add_child(_pad_node())
	# Eigene Gebäude-Modelle (M5.5b): Baubüro, Hangar, Tankstelle, Holzlager, Wachturm,
	# Landeplätze und Windsack.
	buildings = BaseBuildings.new()
	if p_defs != null:
		buildings.pile_at = p_defs.world.log_yard_piles
	buildings.name = "Buildings"
	_base_root.add_child(buildings)
	buildings.build(terrain)
	# Vorgebaute Werkssiedlung der kompakten Welt (M5.5b Teil 3), immer da.
	settlement = Settlement.new()
	_base_root.add_child(settlement)
	settlement.build(terrain)
	_place_root(_base_root, Vector2.ZERO)


## Teile des Basislagers je nach Rodungsradius [param rho] zeigen; das Holzlager füllt sich
## mit [param felled] gefällten Bäumen.
func update_base(rho: float, progress: float = 0.0) -> void:
	var pad: Node3D = _base_root.get_node_or_null("ParkingPad") as Node3D
	if pad != null:
		pad.visible = rho >= PAD_MIN_RHO
	var runway: Node3D = _base_root.get_node_or_null("Runway") as Node3D
	if runway != null:
		runway.visible = rho >= RUNWAY_MIN_RHO
	buildings.update(rho, progress)


## Stellt alle Fahrzeug-Instanzen an ihre Plätze; besetzte (auch das eigene Fahrzeug, das
## [PlayerRig] zeigt) bleiben unsichtbar. [param player] = eigene Spieler-ID.
func sync(state: GameState, player: String) -> void:
	_player = player
	for id: String in state.vehicle_ids():
		var inst: VehicleInstance = state.vehicles[id]
		if not _nodes.has(id):
			var n: Node3D = VehicleModels.build(inst.model)
			n.set_meta("model", inst.model)
			add_child(n)
			_nodes[id] = n
		var node: Node3D = _nodes[id]
		node.set_meta("owner", inst.owner)
		var owner_state: PlayerState = state.player(inst.owner)
		_show_bed(node, owner_state.truck_logs.size() if owner_state != null else 0)
		node.visible = inst.occupant == ""
		node.position = _local(inst.x, inst.z)
		node.rotation = Vector3(0.0, inst.yaw, 0.0)
	for id: String in _nodes.keys():
		if not state.vehicles.has(id):
			_nodes[id].queue_free()
			_nodes.erase(id)
			_running.erase(id)


## Stämme auf der Pritsche eines Pick-ups (nur Modell mit Ladefläche, [member
## DefsFactory.HandLogsDef.truck_model]).
func _show_bed(node: Node3D, n: int) -> void:
	var model: String = node.get_meta("model", "")
	if defs == null or not defs.hand_logs.enabled or model != defs.hand_logs.truck_model:
		return
	var bed: MultiMeshInstance3D = node.get_node_or_null("BedLogs") as MultiMeshInstance3D
	if bed == null:
		if n <= 0 or HandLogView.log_mesh() == null:
			return
		bed = MultiMeshInstance3D.new()
		bed.name = "BedLogs"
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = HandLogView.log_mesh()
		mm.instance_count = defs.hand_logs.truck_bed
		for k: int in mm.instance_count:
			var layer: int = floori(k / float(BED_PER_LAYER))
			var col: int = k % BED_PER_LAYER
			var x: float = (float(col) - (BED_PER_LAYER - 1) * 0.5) * BED_SPACING
			var at: Vector3 = Vector3(x, BED_FLOOR + layer * BED_LAYER, BED_CENTER_Z)
			mm.set_instance_transform(
				k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * BED_LOG_SCALE), at)
			)
		bed.multimesh = mm
		node.add_child(bed)
	bed.multimesh.visible_instance_count = clampi(n, 0, bed.multimesh.instance_count)
	bed.visible = n > 0


## Stämme auf der Pritsche des Fahrzeugs [param node] (Tests).
static func bed_logs(node: Node3D) -> int:
	var bed: MultiMeshInstance3D = node.get_node_or_null("BedLogs") as MultiMeshInstance3D
	return bed.multimesh.visible_instance_count if bed != null and bed.visible else 0


## Wände für die Kollision (M5.7 Teil 2, [WallBoxes]): sichtbare Gebäude des Basislagers, die
## Gebäude der Siedlung und die sichtbaren (geparkten) Fahrzeuge als Grundriss ihres Hüllquaders,
## in den Koordinaten von [param ref] (der Welt-Knoten). Crews, Fahrzeuge und die
## Verfolgerkamera meiden so die ganzen Gebäude samt Innenräumen. Mit [param walkable] = false
## fehlen die begehbaren Gebäude (Paket W): Für den Spieler zu Fuß gelten dort die Innenwände
## und Flächen aus [method player_lists].
func walls(ref: Node3D, walkable: bool = true) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	var inv: Transform3D = ref.global_transform.affine_inverse()
	for node_name: String in buildings.names():
		if not NO_WALLS.has(node_name) and (walkable or not buildings.is_walkable(node_name)):
			_wall_of(buildings.node_of(node_name), inv, out)
	for node_name: String in settlement.building_names():
		if walkable or not settlement.is_walkable(node_name):
			_wall_of(settlement.node_of(node_name), inv, out)
	for iid: String in _nodes:
		_wall_of(_nodes[iid], inv, out)
	return out


## Schlüssel der sichtbaren begehbaren Gebäude im Basislager (ändert sich mit der Rodung).
func interior_key() -> String:
	var key: String = ""
	for node_name: String in buildings.names():
		if buildings.is_walkable(node_name) and buildings.node_of(node_name).visible:
			key += node_name
	return key


## Innenwände (mit Höhe) und begehbare Flächen der begehbaren Gebäude in lokalen
## Render-Koordinaten an [param p_walls] und [param p_floors] anhängen (Paket W). Die Listen in
## Weltkoordinaten werden zwischengespeichert, bis sich die Sichtbarkeit im Basislager ändert.
func player_lists(p_walls: PackedFloat32Array, p_floors: PackedFloat32Array) -> void:
	var key: String = interior_key()
	if key != _interior_key or _interior_walls.is_empty():
		_interior_key = key
		_interior_walls = PackedFloat32Array()
		_interior_floors = PackedFloat32Array()
		buildings.interior_lists(_interior_walls, _interior_floors)
		settlement.interior_lists(_interior_walls, _interior_floors)
	p_walls.append_array(WallBoxes.shifted(_interior_walls, WallBoxes.STRIDE, -origin.x, -origin.z))
	p_floors.append_array(
		WallBoxes.shifted(_interior_floors, WallBoxes.FLOOR_STRIDE, -origin.x, -origin.z)
	)


func _wall_of(n: Node3D, inv: Transform3D, out: PackedFloat32Array) -> void:
	if n == null or not n.is_visible_in_tree():
		return
	if not n.has_meta("wall_box"):
		n.set_meta("wall_box", VehicleModels.visible_bounds(n))
	var box: AABB = n.get_meta("wall_box")
	if box.size.x < 0.2 or box.size.z < 0.2:
		return
	var xf: Transform3D = inv * n.global_transform
	var c: Vector3 = xf * box.get_center()
	var bx: Vector3 = xf.basis.x
	WallBoxes.add(out, c.x, c.z, box.size.x * 0.5, box.size.z * 0.5, atan2(-bx.z, bx.x))


## Eigenes, sichtbares Fahrzeug auf dem Blickstrahl (global, [param dir] normiert) bis
## [param max_t] m: [Modell-ID, Abstand] oder [] (Interaktion per Blick, Playtest-Runde 2).
func pick_vehicle(from: Vector3, dir: Vector3, max_t: float) -> Array:
	var best: Array = []
	for iid: String in _nodes:
		var n: Node3D = _nodes[iid]
		if not n.visible or n.get_meta("owner", "") != _player:
			continue
		var t: float = ray_node(n, from, dir)
		if t >= 0.0 and t <= max_t and (best.is_empty() or t < (best[1] as float)):
			best = [str(n.get_meta("model", "")), t]
	return best


## Sichtbares Gebäude (Basislager, Siedlung) auf dem Blickstrahl bis [param max_t] m:
## [Knoten-Name, Abstand] oder [].
func pick_building(from: Vector3, dir: Vector3, max_t: float) -> Array:
	var best: Array = []
	var nodes: Array[Node3D] = []
	var names: PackedStringArray = []
	for node_name: String in buildings.names():
		if not NO_WALLS.has(node_name):
			nodes.append(buildings.node_of(node_name))
			names.append(node_name)
	for node_name: String in settlement.building_names():
		nodes.append(settlement.node_of(node_name))
		names.append(node_name)
	for k: int in nodes.size():
		var n: Node3D = nodes[k]
		if n == null or not n.is_visible_in_tree():
			continue
		# Im begehbaren Gebäude (Paket W) steht kein Name im Fadenkreuz: Man sieht ja, wo man ist.
		var walkable: bool = buildings.is_walkable(names[k]) or settlement.is_walkable(names[k])
		if walkable and _inside(n, from):
			continue
		var t: float = ray_node(n, from, dir)
		if t >= 0.0 and t <= max_t and (best.is_empty() or t < (best[1] as float)):
			best = [names[k], t]
	return best


func _inside(n: Node3D, p: Vector3) -> bool:
	if not n.has_meta("wall_box"):
		n.set_meta("wall_box", VehicleModels.visible_bounds(n))
	var box: AABB = n.get_meta("wall_box")
	return box.has_point(n.global_transform.affine_inverse() * p)


## Abstand auf dem Strahl bis zur sichtbaren Hülle von [param n] (lokaler Quader, wie die
## Kollision); −1 ohne Treffer.
static func ray_node(n: Node3D, from: Vector3, dir: Vector3) -> float:
	if not n.has_meta("wall_box"):
		n.set_meta("wall_box", VehicleModels.visible_bounds(n))
	var box: AABB = n.get_meta("wall_box")
	if box.size.x < 0.2 or box.size.z < 0.2:
		return -1.0
	var inv: Transform3D = n.global_transform.affine_inverse()
	var hit: Variant = box.intersects_ray(inv * from, inv.basis * dir)
	if hit == null:
		return -1.0 if not box.has_point(inv * from) else 0.0
	return (n.global_transform * (hit as Vector3)).distance_to(from)


## Abstellplatz des eigenen Fahrzeugs [param id] (Weltmeter x, z, Kurs): die Instanz im
## Spielstand oder der Heimatplatz am Basislager.
func parked_or_default(state: GameState, id: String) -> PackedFloat64Array:
	var inst: VehicleInstance = Fleet.instance_of(state, _player, id)
	return inst.pose() if inst != null else home_slot(id)


## Platz am Basislager ([method Fleet.home_slot]).
func home_slot(id: String) -> PackedFloat64Array:
	return Fleet.home_slot(defs, id)


## Außenmodell des eigenen Fahrzeugs [param id] (Modell-ID; oder null).
func node_of(id: String) -> Node3D:
	for iid: String in _nodes:
		var n: Node3D = _nodes[iid]
		if n.get_meta("model", "") == id and n.get_meta("owner", "") == _player:
			return n
	return null


## Das nächste sichtbare eigene Fahrzeug innerhalb [param max_dist] m um [param local_pos]
## (Modell-ID, "" = keins). Gemessen wird bis zum Rand des Modells (halbe Länge).
func nearest_vehicle(local_pos: Vector3, max_dist: float) -> String:
	var best: String = ""
	var best_d: float = INF
	for iid: String in _nodes:
		var n: Node3D = _nodes[iid]
		if not n.visible or n.get_meta("owner", "") != _player:
			continue
		var id: String = n.get_meta("model", "")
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


## Abgestellte Fahrzeuge zeigen ihre Ruhe-Animation bzw. Abstell-Pose; das eigene Fahrzeug
## ist unsichtbar (Cockpit). [method run_all] schaltet alle auf die Bewegungs-Animationen
## (Räder, Rotoren, Propeller, Triebwerke) – die Fuhrpark-Screenshots nutzen das.
func run_all(on: bool = true) -> void:
	_running.clear()
	for iid: String in _nodes:
		VehicleModels.run(_nodes[iid], _nodes[iid].get_meta("model", "") as String, on)


## Das eigene Fahrzeug [param id] (Modell-ID) wurde gerade abgestellt oder geliefert: Flügler
## spielen ihre Abstell-Animation (Rampe, Fahrwerk, Ladebucht), sonst laufen Räder, Rotoren
## und Propeller [constant SPIN_DOWN_S] s aus. false, wenn das Fahrzeug nicht zu sehen ist.
func pulse(id: String) -> bool:
	for iid: String in _nodes:
		var n: Node3D = _nodes[iid]
		if n.get_meta("model", "") != id or n.get_meta("owner", "") != _player:
			continue
		if not n.visible:
			return false
		if not VehicleModels.park(n, id):
			VehicleModels.run(n, id, true)
			_running[iid] = SPIN_DOWN_S
		return true
	return false


## true, solange die Instanz des eigenen Fahrzeugs [param id] nach [method pulse] ausläuft.
func is_running(id: String) -> bool:
	for iid: String in _running:
		if _nodes.has(iid) and _nodes[iid].get_meta("model", "") == id:
			return true
	return false


func _process(delta: float) -> void:
	if _running.is_empty():
		return
	for iid: String in _running.keys():
		var left: float = _running[iid] - delta
		if left > 0.0 and _nodes.has(iid):
			_running[iid] = left
			continue
		_running.erase(iid)
		if _nodes.has(iid):
			VehicleModels.run(_nodes[iid], _nodes[iid].get_meta("model", "") as String, false)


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
	var c: Vector2 = Fleet.PARK_PAD_CENTER
	var size: Vector2 = Fleet.PARK_PAD_HALF * 2.0
	m.box(_v(c, 0.03), Vector3(size.x, 0.06, size.y), PAD_COLOR)
	for i: int in 4:
		var x: float = c.x - size.x * 0.5 + PARK_SPACING * (float(i) + 0.2)
		m.box(_v(Vector2(x, c.y), 0.07), Vector3(0.3, 0.02, size.y * 0.8), RUNWAY_MARK)
	var sign_at: Vector2 = c + Vector2(size.x * 0.5 + 2.0, -size.y * 0.5)
	m.tube(_v(sign_at, 0.0), _v(sign_at, 2.6), 0.08, 0.08, 6, POLE_COLOR)
	m.bevel_box(_v(sign_at, 2.9), Vector3(2.6, 1.0, 0.16), 0.08, SIGN_COLOR)
	m.box(_v(sign_at, 2.9) + Vector3(0.0, 0.0, 0.09), Vector3(2.1, 0.18, 0.02), CONTAINER_COLOR)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ParkingPad"
	mi.mesh = m.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

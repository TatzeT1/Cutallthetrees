class_name FactoryVehiclesView
extends Node3D
## Lieferwagen zwischen Verladestation und Markt (M5.9 Teil 2, Paket E; `docs/HOLZWIRTSCHAFT.md`
## 4.4, 10.2): ein MultiMesh je Modell, Lage aus der Polylinie des Wegs. Zwei Quellen:
## - [method set_vehicles]: echte [FactoryLogistics.Vehicle] samt Straßengraph (Positionen des
##   Graphen sind Weltmeter); Phase und Rest-Takte bestimmen den Fortschritt, zwischen den
##   Takten wird mit der Zeit seit dem letzten Takt verfeinert.
## - sonst ein Platzhalter: je Station ein Wagen auf einer geraden Strecke, der nach einer
##   Ladezeit hin- und zurückfährt (reine Zeitfunktion, damit Demos und Screenshots Lkw zeigen,
##   bevor die Session-Integration Fahrzeuge liefert).
## Reine Ansicht: nichts hiervon wirkt auf den Spielstand.

const MODEL: String = "vehicles/delivery_van"
## Maßstab des Wagens (5,55 m lang wirkte neben der Verladestation, 3,9 m breit, zu groß).
const VAN_SCALE: float = 0.85
## Platzhalter: Wartezeit beim Beladen, Länge der Strecke und Tempo.
const DEMO_LOAD_S: float = 6.0
const DEMO_ROAD_M: float = 90.0
const DEMO_SPEED: float = 9.0
## Abstand der Parkposition vor der Stationsfront (m).
const PARK_M: float = FactoryLand.PARK_M
const MAX_DRAW_M: float = 400.0

var fd: DefsFactory3.Factory3Def = null
var map: FactoryMap = null
var sim: FactorySim = null
var ground: Callable = Callable()
## true: Platzhalterfahrten, auch wenn Fahrzeuge gesetzt sind.
var demo: bool = true
## Zeit des Platzhalters (s); Screenshots setzen sie, damit der Wagen an einer Stelle steht.
var clock: float = 0.0

var _vehicles: Array = []
var _graph: FactoryLogistics.RoadGraph = null
## Straßengraph je Station (Weltmeter); fehlt eine Station, gilt [member _graph].
var _graphs: Dictionary = {}
var _since: float = 0.0
var _tick: int = -1
var _inst: MultiMeshInstance3D = null
var _eye: Vector3 = Vector3.ZERO
var _stations: PackedInt32Array = []
var _rev: int = -1
var _drawn: int = 0


func bind(p_map: FactoryMap, p_sim: FactorySim, p_fd: DefsFactory3.Factory3Def) -> void:
	map = p_map
	sim = p_sim
	fd = p_fd
	_rev = -1
	if _inst == null:
		var mesh: Mesh = FactoryMeshes.mesh(MODEL)
		if mesh == null:
			mesh = FactoryMeshes.placeholder("van", Vector3(2.4, 2.8, 7.0), Color(0.9, 0.9, 0.9))
		_inst = FactoryMm.make(mesh, 16, false, false, "Vans")
		add_child(_inst)


## Echte Fahrzeuge der Logistik; [param graph] liefert die Knotenorte (Weltmeter).
func set_vehicles(
	vehicles: Array, graph: FactoryLogistics.RoadGraph, graphs: Dictionary = {}
) -> void:
	_vehicles = vehicles
	_graph = graph
	_graphs = graphs
	demo = vehicles.is_empty()


func update(dt: float, eye: Vector3) -> void:
	if map == null or _inst == null:
		return
	_eye = eye
	clock += dt
	if map.rev != _rev:
		_rev = map.rev
		_stations = PackedInt32Array()
		for p: FactoryMap.Part in map.parts_sorted():
			if p.type == "truck_station":
				_stations.append(p.id)
	if sim != null and sim.tick_no != _tick:
		_tick = sim.tick_no
		_since = 0.0
	_since += dt
	_draw()


func drawn() -> int:
	return _drawn


## Wagen des Platzhalters an Station [param id] zur Zeit [param t]: Weltlage und Fahrtrichtung
## (normiert, x/z); Vector3.INF, wenn die Station fehlt. Reine Funktion der Zeit (Tests).
func demo_pose(id: int, t: float) -> Array:
	var p: FactoryMap.Part = map.part(id)
	if p == null:
		return [Vector3.INF, Vector2.ZERO]
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var c: Vector2i = FactoryMap.center_m(def, p)
	var dir: Vector2 = Vector2(FactoryMap.rotate(Vector2i(0, 1), p.rot))
	var start: Vector2 = Vector2(c) + dir * (float(def.size.y) + PARK_M)
	var drive: float = DEMO_ROAD_M / DEMO_SPEED
	var cyc: float = DEMO_LOAD_S + 2.0 * drive
	var k: float = fposmod(t + float(id) * 3.7, cyc)
	var s: float = 0.0
	var heading: Vector2 = dir
	if k >= DEMO_LOAD_S:
		var m: float = k - DEMO_LOAD_S
		if m < drive:
			s = m * DEMO_SPEED
		else:
			s = DEMO_ROAD_M - (m - drive) * DEMO_SPEED
			heading = -dir
	var at: Vector2 = start + dir * s
	# Kartenrahmen → Welt (z = −y).
	var wat: Vector2 = FactoryWorks.to_world(at)
	var gy: float = 0.0
	if ground.is_valid():
		gy = ground.call(wat.x, wat.y)
	return [Vector3(wat.x, gy, wat.y), FactoryWorks.to_world(heading)]


## Lage eines echten Fahrzeugs: Polylinie des Wegs aus dem Graphen, Fortschritt aus Phase und
## Rest-Takten (verfeinert um [param frac] Takte); Vector3.INF ohne Weg.
func vehicle_pose(v: FactoryLogistics.Vehicle, frac: float) -> Array:
	if v.route == null or v.route.path == null:
		return [Vector3.INF, Vector2.ZERO]
	var g: FactoryLogistics.RoadGraph = _graphs.get(v.route.station_id, _graph)
	if g == null:
		return [Vector3.INF, Vector2.ZERO]
	var pts: PackedVector2Array = PackedVector2Array()
	for n: int in v.route.path.nodes:
		pts.append(g.position(n))
	if pts.size() < 2:
		return [Vector3.INF, Vector2.ZERO]
	var total: float = 0.0
	for i: int in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var all: int = maxi(v.route.one_way_ticks(fd.tick_hz), 1)
	var f: float = 0.0
	var rev: bool = false
	if v.phase == FactoryLogistics.Vehicle.DRIVE_OUT:
		f = 1.0 - clampf((float(v.rest) - frac) / float(all), 0.0, 1.0)
	elif v.phase == FactoryLogistics.Vehicle.DRIVE_BACK:
		f = clampf((float(v.rest) - frac) / float(all), 0.0, 1.0)
		rev = true
	var d: float = f * total
	var at: Vector2 = pts[0]
	var dir: Vector2 = (pts[1] - pts[0]).normalized()
	for i: int in range(1, pts.size()):
		var seg: float = pts[i].distance_to(pts[i - 1])
		dir = (pts[i] - pts[i - 1]).normalized()
		if d <= seg or i == pts.size() - 1:
			at = pts[i - 1] + dir * minf(d, seg)
			break
		d -= seg
	var gy: float = 0.0
	if ground.is_valid():
		gy = ground.call(at.x, at.y)
	return [Vector3(at.x, gy, at.y), -dir if rev else dir]


func _draw() -> void:
	var poses: Array[Array] = []
	if demo:
		for id: int in _stations:
			poses.append(demo_pose(id, clock))
	else:
		var frac: float = _since * float(fd.tick_hz)
		for v: Variant in _vehicles:
			poses.append(vehicle_pose(v as FactoryLogistics.Vehicle, frac))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(maxi(poses.size(), 1) * FactoryMm.XF)
	var n: int = 0
	for ps: Array in poses:
		var at: Vector3 = ps[0]
		if at == Vector3.INF or at.distance_to(_eye) > MAX_DRAW_M:
			continue
		var h: Vector2 = ps[1]
		# Modellfront ist −z.
		var yaw: float = atan2(-h.x, -h.y)
		FactoryMm.put(
			buf, n, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * VAN_SCALE), at)
		)
		n += 1
	_drawn = n
	FactoryMm.commit(_inst, buf, n)

class_name FactoryLink
extends RefCounted
## Anschluss des Werks der Fabrik F3 an die Partie (M5.9, Paket E → Spiel): hält die
## [FactoryWorld] und gleicht sie mit `state.works` ab. Ausgelagert aus [GameWorld] (Dateigrenze).
## - [method sync]: neues Werk (Laden, erstes Teil) → [method FactoryWorld.bind]; die Ansichten
##   zeichnen bei Änderungen der Karte (`map.rev`) selbst neu; bei `works.revision` und jedem
##   Aufruf werden die Lieferwagen samt Weltgraph der Wege nachgeführt.
## - [method shift_origin]: Rebase des Render-Ursprungs.
## Läuft die alte Fabrik F2 (`factory3.active = false`), bleibt alles aus; dann zeichnet
## [FactoryView].

## Teile, die man nicht durchläuft (Maschinen, Lager, Stationen ...); Bänder, Verteiler und
## Fundamente sind begehbar.
const SOLID_KINDS: PackedStringArray = [
	DefsFactory3.KIND_MACHINE,
	DefsFactory3.KIND_PLANT,
	DefsFactory3.KIND_INTAKE,
	DefsFactory3.KIND_STORAGE,
	DefsFactory3.KIND_STATION,
	DefsFactory3.KIND_TANK,
	DefsFactory3.KIND_NODE,
]
## Spielraum der Kollisionsboxen gegenüber der Grundfläche (m je Seite).
const WALL_INSET: float = 0.05

var view: FactoryWorld = FactoryWorld.new()

var _works: FactoryWorks = null
var _revision: int = -1
var _van_count: int = -1
var _walls: PackedFloat32Array = PackedFloat32Array()
var _walls_rev: int = -1


## Hängt die Ansicht an [param parent]; [param terrain] liefert die Geländehöhe.
func setup(parent: Node3D, origin: WorldOrigin, terrain: Terrain) -> void:
	view.name = "WorksView"
	view.set_origin(origin)
	view.ground = Callable(terrain, "height")
	view.visible = false
	view.set_process(false)
	parent.add_child(view)


## Gleicht mit der Partie ab (je Bild; ohne Änderung fast kostenlos).
func sync(session: GameSession) -> void:
	if session == null or session.state == null or not Factory.f3(session.defs):
		_off()
		return
	var w: FactoryWorks = session.state.works
	if w == null or w.is_empty():
		_off()
		return
	if w != _works:
		_works = w
		_revision = -1
		_van_count = -1
		view.bind(w.map, w.sim)
	view.visible = true
	view.set_process(true)
	if w.revision != _revision or w.vans.size() != _van_count:
		_revision = w.revision
		_van_count = w.vans.size()
		_sync_vans(session.defs, w)


## Das Werk der Partie (null ohne Werk oder bei der alten Fabrik F2).
func works() -> FactoryWorks:
	return _works if view.visible else null


## Kollisionsboxen ([WallBoxes], Weltmeter x/z) der festen Teile aus Grundfläche und Höhe
## ([method BuildPick.part_box]); leer ohne Werk. Wird nur bei einer geänderten Karte neu gebaut.
func walls() -> PackedFloat32Array:
	var w: FactoryWorks = works()
	if w == null:
		return PackedFloat32Array()
	if w.map.rev == _walls_rev and not _walls.is_empty():
		return _walls
	_walls_rev = w.map.rev
	_walls = solid_walls(w)
	return _walls


## Kollisionsboxen der festen Teile von [param w] (Weltmeter x/z, ohne Höhenangabe).
static func solid_walls(w: FactoryWorks) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for id: int in w.map.ids():
		var p: FactoryMap.Part = w.map.part(id)
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if def == null or not SOLID_KINDS.has(def.kind):
			continue
		var r: Rect2 = FactoryWorks.rect_world(p.cx, p.cz, FactoryMap.rotated_size(def, p.rot))
		var c: Vector2 = r.get_center()
		var hx: float = r.size.x * 0.5 - WALL_INSET
		var hz: float = r.size.y * 0.5 - WALL_INSET
		WallBoxes.add(out, c.x, c.y, hx, hz, 0.0)
	return out


## Teil auf dem Blickstrahl ([param org] Welt-Meter, [param dir] normiert) bis [param max_t] m:
## {id, t}, id −1 ohne Treffer. Dieselben Quader wie der Bau-Modus ([BuildPick]).
func pick(org: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	var w: FactoryWorks = works()
	if w == null:
		return {"id": -1, "t": INF}
	return BuildPick.ray_part(w.fd, w.map, view.ground, org, dir, true, max_t)


func shift_origin(delta: Vector3) -> void:
	view.shift_origin(delta)


## Ein Werk steht (Ansicht sichtbar).
func active() -> bool:
	return view.visible


func _off() -> void:
	if view.visible:
		view.visible = false
		view.set_process(false)
	_works = null


func _sync_vans(defs: Defs, w: FactoryWorks) -> void:
	var graphs: Dictionary = {}
	for id: int in w.route_path:
		var g: FactoryLogistics.RoadGraph = _world_graph(defs, w, id)
		if g != null:
			graphs[id] = g
	view.vehicles.set_vehicles(w.vans, null, graphs)
	# Ohne Fahrzeuge keine Platzhalter-Wagen (nur Demos und Screenshots zeigen sie).
	view.vehicles.demo = false


## Straßengraph der Route der Station [param id] in Weltmetern: Knoten 0 vor der Station, 1 am
## Ende des Geländestücks, 2 am Markt (Händler, der Hafen liegt in dessen Richtung).
func _world_graph(defs: Defs, w: FactoryWorks, id: int) -> FactoryLogistics.RoadGraph:
	var part: FactoryMap.Part = w.map.part(id)
	var path: FactoryLogistics.Path = w.route_path.get(id)
	if part == null or path == null:
		return null
	var def: DefsFactory3.PartDef = w.fd.part(part.type)
	var c: Vector2i = FactoryMap.center_m(def, part)
	var dir: Vector2 = Vector2(FactoryMap.rotate(Vector2i(0, 1), part.rot))
	var start: Vector2 = FactoryWorks.to_world(
		Vector2(c) + dir * (float(def.size.y) + FactoryVehiclesView.PARK_M)
	)
	var trader: Vector2 = defs.hand_logs.trader
	var way: Vector2 = trader - start
	way = way.normalized() if way.length() > 0.01 else Vector2.RIGHT
	var off_m: float = float(path.off_cm) * 0.01
	var total: float = float(path.length_cm()) * 0.01
	var g: FactoryLogistics.RoadGraph = FactoryLogistics.RoadGraph.new()
	g.add_node(0, start)
	g.add_node(1, start + way * off_m)
	g.add_node(2, start + way * total)
	return g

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
## Der Hafen-Knoten wird nur alle so viele Bilder geprüft.
const HARBOR_CHECK_FRAMES: int = 30

var view: FactoryWorld = FactoryWorld.new()

var _terrain: Terrain = null
var _frames: int = 0
var _works: FactoryWorks = null
var _revision: int = -1
var _van_count: int = -1
var _walls: PackedFloat32Array = PackedFloat32Array()
var _walls_rev: int = -1


## Hängt die Ansicht an [param parent]; [param terrain] liefert die Geländehöhe.
func setup(parent: Node3D, origin: WorldOrigin, terrain: Terrain) -> void:
	_terrain = terrain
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
		view.logistics.setup(
			_terrain, session.defs.factory3.logistics, session.state.world_seed, w.fd.tick_hz
		)
	view.visible = true
	view.set_process(true)
	if w.revision != _revision or w.vans.size() != _van_count:
		_revision = w.revision
		_van_count = w.vans.size()
		sync_routes(view, session.defs, w, session.state.world_seed)
	_frames += 1
	if _frames % HARBOR_CHECK_FRAMES == 1:
		view.logistics.set_harbor(
			FactoryLand.market_unlocked(session.defs, session.state, "harbor")
		)
	view.logistics.set_ship(w.ship)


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


## Gleicht Lieferwagen, Pisten und Hafen der Ansicht [param fw] mit den Routen des Werks ab.
static func sync_routes(fw: FactoryWorld, defs: Defs, w: FactoryWorks, seed_value: int) -> void:
	var graphs: Dictionary = {}
	var roads: Array = []
	var ids: Array = w.route_path.keys()
	ids.sort()
	for id: int in ids:
		var part: FactoryMap.Part = w.map.part(id)
		if part == null or not w.route_market.has(id):
			continue
		var g: FactoryLogistics.RoadGraph = FactoryLand.route_graph(
			defs, FactoryLand.park_point(w.fd, part), w.route_market[id], seed_value
		)
		if g == null:
			continue
		graphs[id] = g
		roads.append(
			PackedVector2Array([g.position(0), g.position(1), g.position(2), g.position(3)])
		)
	fw.vehicles.set_vehicles(w.vans, null, graphs)
	fw.logistics.set_routes(roads)
	# Ohne Fahrzeuge keine Platzhalter-Wagen (nur Demos und Screenshots zeigen sie).
	fw.vehicles.demo = false

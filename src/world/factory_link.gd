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

var view: FactoryWorld = FactoryWorld.new()

var _works: FactoryWorks = null
var _revision: int = -1
var _van_count: int = -1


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

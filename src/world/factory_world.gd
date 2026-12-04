class_name FactoryWorld
extends Node3D
## Das Werk der Fabrik F3 in der Welt (M5.9 Teil 2, Paket E; `docs/HOLZWIRTSCHAFT.md` 10): fasst
## die Ansichten zusammen und ist der einzige Anschluss für die Session: nach dem Anlegen genügt
## [method bind] mit Karte und Simulation, danach läuft alles in `_process` (Auge aus der
## aktiven Kamera) oder über [method step]. Kinder tragen Weltkoordinaten; der Wurzelknoten
## folgt dem Render-Ursprung ([method shift_origin]).
##
## - [FactoryPartsView]: Bauteile je Modell, Nah/Fern, Bandstufen-Streifen,
## - [FactoryItemsView]: Teile auf den Bändern, zwischen den Takten interpoliert,
## - [FactoryVehiclesView]: Lieferwagen,
## - [FactoryFxView]: Statusleuchten, Lager-Füllstand, Rauch und Fackel,
## - [FactoryAnimView]: Betriebsanimation der laufenden Maschinen in der Nähe,
## - [LogisticsView]: Pisten der Lkw-Routen, Händler-Bucht, Hafen mit Kai, Kran und Schiff.

var origin: WorldOrigin = WorldOrigin.new()
var parts: FactoryPartsView = FactoryPartsView.new()
var items: FactoryItemsView = FactoryItemsView.new()
var vehicles: FactoryVehiclesView = FactoryVehiclesView.new()
var fx: FactoryFxView = FactoryFxView.new()
var anim: FactoryAnimView = FactoryAnimView.new()
var pad_view: FactoryPadView = FactoryPadView.new()
var logistics: LogisticsView = LogisticsView.new()
## Geländehöhe (x, z) → m für alle Ansichten (ungültig: 0).
var ground: Callable = Callable():
	set(v):
		ground = v
		parts.ground = v
		items.ground = v
		vehicles.ground = v
## false: Zeit bleibt stehen (Screenshots); [method step] rechnet trotzdem.
var running: bool = true
var map: FactoryMap = null
var sim: FactorySim = null
## Demo-Werk, dessen Simulation in Echtzeit mitläuft (Benchmark, Screenshots); sonst null.
var demo: FactoryDemo = null


func _init() -> void:
	name = "FactoryWorld"
	parts.name = "Parts"
	items.name = "Items"
	vehicles.name = "Vehicles"
	fx.name = "Fx"
	anim.name = "Anim"
	logistics.name = "Logistics"
	for n: Node3D in [pad_view, parts, items, vehicles, fx, anim, logistics]:
		add_child(n)


func _ready() -> void:
	_place_root()


## Verbindet das Werk mit Karte und Simulation (Definitionen aus der Simulation).
func bind(p_map: FactoryMap, p_sim: FactorySim) -> void:
	map = p_map
	sim = p_sim
	parts.bind(map, sim, sim.fd)
	items.bind(map, sim, sim.fd)
	vehicles.bind(map, sim, sim.fd)
	fx.bind(map, sim, sim.fd, parts)
	anim.bind(map, sim, sim.fd, parts)


## Setzt den Render-Ursprung (Welt → lokal) und platziert den Wurzelknoten.
func set_origin(p_origin: WorldOrigin) -> void:
	origin = p_origin
	_place_root()


func shift_origin(_delta: Vector3) -> void:
	_place_root()


## Ein Schritt mit Zeit [param dt] und Auge [param eye] (Weltkoordinaten).
func step(dt: float, eye: Vector3) -> void:
	if map == null or sim == null:
		return
	_place_root()
	pad_view.update()
	parts.update(dt, eye)
	fx.running = running
	fx.update(dt, eye)
	anim.running = running
	anim.update(dt, eye)
	items.update(dt, eye)
	vehicles.update(dt, eye)
	logistics.running = running
	logistics.update(dt)


func _process(delta: float) -> void:
	if map == null or not is_inside_tree():
		return
	if demo != null and running:
		demo.advance(delta)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	step(delta if running else 0.0, cam.global_position - global_position)


## Kennzahlen aller Ansichten: `tris`, `shadow`, `draws`, `instances`, `items_full`, `items_box`.
func stats() -> Dictionary:
	var a: Dictionary = parts.stats()
	var b: Dictionary = items.stats()
	var sh: Vector2i = items.shown()
	var a_tris: int = a["tris"]
	var b_tris: int = b["tris"]
	var a_draws: int = a["draws"]
	var b_draws: int = b["draws"]
	var a_inst: int = a["instances"]
	var b_inst: int = b["instances"]
	var shadow: int = a["shadow"]
	var tris: int = a_tris + b_tris
	var draws: int = a_draws + b_draws + 3
	var inst: int = a_inst + b_inst
	var van: MultiMeshInstance3D = null
	if vehicles.get_child_count() > 0:
		van = vehicles.get_child(0) as MultiMeshInstance3D
	tris += FactoryMm.tris_of(van)
	return {
		"tris": tris,
		"shadow": shadow,
		"draws": draws,
		"instances": inst,
		"items_full": sh.x,
		"items_box": sh.y,
		"smoke": fx.smoking(),
	}


func _place_root() -> void:
	position = origin.to_local(0.0, 0.0, 0.0)

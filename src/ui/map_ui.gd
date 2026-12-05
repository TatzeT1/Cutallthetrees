class_name MapUi
extends Node
## Verbindet große Karte ([MapView], Taste M) und Minimap ([Minimap], HUD) mit Welt und Spielstand
## (M6 Teil 4): stellt aus der Welt die Eingaben zusammen ([MapModel.Inputs]: Spielerlage und
## Blickrichtung, Rodungsfront, Feldbüro, Fahrzeuge, Abholwege), rechnet den Inhalt
## ([MapModel.collect]) und füttert beide Karten. Startet das Zeichnen der Gelände-Bilder im
## Hintergrund ([MapTexture]). Die Minimap folgt dem Schalter der Einstellungen ([MapSettings]).

## Inhalt der Minimap höchstens so oft neu sammeln (s).
const SNAPSHOT_EVERY_S: float = 0.5
## Ausschnitt der Minimap (Radius in m): zu Fuß, im Fahrzeug, in der Luft.
const RADIUS_FOOT: float = 150.0
const RADIUS_VEHICLE: float = 220.0
const RADIUS_AIR: float = 1000.0
## Längste Zahl gezeichneter Abholwege.
const MAX_CARRIER_ROUTES: int = 12

var view: MapView
var hud: Hud
var world: GameWorld

var _left: float = 0.0
var _textures_seen: bool = false


## Baut die Karten in die Hauptszene [param main] (UI-Ebene und HUD).
static func attach(main: Node, w: GameWorld, h: Hud, settings: SettingsMenu) -> MapUi:
	var ui: MapUi = MapUi.new()
	ui.name = "MapUi"
	main.add_child(ui)
	ui.world = w
	ui.hud = h
	ui.view = MapView.new()
	main.get_node("UI").add_child(ui.view)
	ui.view.provider = ui.snapshot
	h.map_pressed.connect(ui._on_map_pressed)
	settings.minimap_changed.connect(ui.set_minimap_visible)
	ui.set_minimap_visible(settings.minimap_on)
	return ui


func _ready() -> void:
	MapTexture.request()


func _exit_tree() -> void:
	MapTexture.wait_done()


## Minimap zeigen oder verstecken (Einstellung).
func set_minimap_visible(on: bool) -> void:
	hud.minimap().visible = on


## Klick auf den Karten-Knopf des HUD (wie die Taste M).
func _on_map_pressed() -> void:
	if not view.can_open.is_valid() or view.can_open.call():
		view.set_open(true)


func _process(delta: float) -> void:
	if not GameManager.is_running():
		return
	var mm: Minimap = hud.minimap()
	if MapTexture.poll() and not _textures_seen:
		_textures_seen = true
		mm.redraw_content()
	if not mm.visible:
		return
	var pw: PackedFloat64Array = world.player_world()
	mm.set_player(Vector2(pw[0], pw[1]), _heading())
	mm.set_radius(_mini_radius())
	_left -= delta
	if _left <= 0.0:
		refresh_minimap()


## Minimap sofort mit frischem Inhalt füllen (nach dem Laden, Screenshots).
func refresh_minimap() -> void:
	_left = SNAPSHOT_EVERY_S
	hud.minimap().set_snapshot(snapshot(), GameManager.session.state.progress.markers.all())


func _mini_radius() -> float:
	if world.rig.is_flying():
		return RADIUS_AIR
	return RADIUS_VEHICLE if world.rig.in_vehicle() else RADIUS_FOOT


func _heading() -> float:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	return CompassMath.heading_of(-cam.global_transform.basis.z)


## Eingaben aus der Welt (Spieler, Front, Büro, Fahrzeuge, Abholwege).
func inputs() -> MapModel.Inputs:
	var inp: MapModel.Inputs = MapModel.Inputs.new()
	var st: GameState = GameManager.session.state
	var pw: PackedFloat64Array = world.player_world()
	inp.player = Vector2(pw[0], pw[1])
	inp.heading = _heading()
	inp.own_player = GameManager.local_player()
	var pat: ClearingPattern = world.renderer.pattern
	inp.conc_rho = pat.max_effective_radius
	inp.front_rho = minf(world.renderer.clear_radius, pat.max_effective_radius)
	inp.border = world.border_view.border.polyline(120)
	inp.office = world.fleet_view.office_position()
	for id: String in st.fleet_owned:
		if id == world.rig.vehicle_id:
			continue
		var at: PackedFloat64Array = world.fleet_view.parked_or_default(st, id)
		inp.vehicles.append(Vector2(at[0], at[1]))
	if _has_carriers(st):
		_add_routes(inp, world.logs.piles.hand_sites)
		_add_routes(inp, world.logs.piles.front_sites)
	return inp


func _add_routes(inp: MapModel.Inputs, sites: Array[PilePlan.Site]) -> void:
	for s: PilePlan.Site in sites:
		if inp.carrier_routes.size() >= MAX_CARRIER_ROUTES:
			return
		if s.route.size() >= 2:
			inp.carrier_routes.append(s.route)


func _has_carriers(st: GameState) -> bool:
	for n: Variant in st.progress.piles.crews.values():
		if (n as int) > 0:
			return true
	return false


## Inhalt der Karte aus dem laufenden Spiel.
func snapshot() -> MapModel.Snapshot:
	return MapModel.collect(GameManager.session, inputs(), TerrainMap.shared())

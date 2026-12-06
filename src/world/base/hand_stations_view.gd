class_name HandStationsView
extends Node3D
## Alle Hand-Stationen der Basis in der Szene (Paket B10): je gekaufter Station ein
## [HandStationNode] (aus dem Spielstand `base.hand` nachgeführt), dazu die Marke des
## Richtplatzes der nächsten Stufe ([HandSpots]), an der E die Station kauft. Beantwortet die
## Blickprüfung ([method target_at]) und führt den Umrüst-Wechsel einer Station vor. Die Lage
## kommt aus dem Kern ([method HandStations.center_world]), der Grundriss geht als Hindernis in
## die Raumwände.

const REFRESH_S: float = 0.25
const REACH_VIEW: float = 7.0
## Marke des Richtplatzes: Farbe und Höhe (m).
const GHOST_COLOR: Color = Color(0.4, 0.85, 0.45, 0.35)
const GHOST_H: float = 0.12

var nodes: Dictionary[String, HandStationNode] = {}
## Station, deren Verwandlung noch aussteht (Umrüst-Moment): ihre Ansicht bleibt Handwerkzeug.
var holding: String = ""
## Richtplatz der nächsten Stufe: Stations-ID ("" = keiner) und Feld.
var spot_id: String = ""
var spot_cell: Vector2i = HandSpots.NONE

var _walls: PackedFloat32Array = PackedFloat32Array()
var _clock: float = REFRESH_S
var _ghost: Node3D = null
var _ghost_label: Label3D = null
var _ghost_key: String = ""
var _ghost_half: Vector3 = Vector3.ONE
var _spot_key: String = ""


func setup(p_walls: PackedFloat32Array) -> void:
	name = "HandStationsView"
	_walls = p_walls
	sync()


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= REFRESH_S:
		_clock = 0.0
		sync()


## Ansicht an den Spielstand angleichen: neue Stationen aufstellen, umgerüstete verwandeln,
## Richtplatz nachführen. [param animate] spielt die Verwandlung ab.
func sync(animate: bool = false) -> void:
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	for sd: DefsHandStations.StationDef in s.defs.base.hand.stations:
		var rec: Dictionary = HandStations.record(s.state, sd.id)
		if rec.is_empty():
			if nodes.has(sd.id):
				nodes[sd.id].queue_free()
				nodes.erase(sd.id)
			continue
		var n: HandStationNode = nodes.get(sd.id)
		if n == null:
			n = _spawn(s, sd, rec)
		var auto: bool = HandStations.is_automated(s.state, sd.id)
		if auto != n.automated and sd.id != holding:
			n.set_automated(auto, animate)
	_sync_spot(s)


func _spawn(s: GameSession, sd: DefsHandStations.StationDef, rec: Dictionary) -> HandStationNode:
	var at: Vector2 = HandStations.center_world(s.defs, rec, sd)
	var pd: DefsFactory3.PartDef = s.defs.factory3.part(sd.machine)
	var size: Vector2i = FactoryMap.rotated_size(pd, GameState._int(rec, "rot", 0))
	var foot: Vector2 = Vector2(size) * DefsFactory3.CELL_M * 0.9
	var n: HandStationNode = HandStationNode.new()
	add_child(n)
	n.build(sd, at, yaw_to_room(at, BaseLayout.hand_room_center(s.defs.base)), foot)
	n.add_collider(_walls)
	nodes[sd.id] = n
	return n


## Drehung (rad), mit der die Front (−Z) eines Modells an [param at] zur Raummitte zeigt.
static func yaw_to_room(at: Vector2, center: Vector2 = Vector2.ZERO) -> float:
	var d: Vector2 = at - center
	if d.length() < 0.01:
		return 0.0
	return atan2(d.x, d.y)


# --- Richtplatz ----------------------------------------------------------------------------


func _sync_spot(s: GameSession) -> void:
	var next: String = HandStations.next_station(s.defs, s.state)
	var id: String = ""
	if next != "" and HandStations.row_state(s.defs, s.state, next) == HandStations.ROW_AVAILABLE:
		id = next
	var rev: int = s.state.works.map.rev if s.state.works != null else -1
	var key: String = "%s|%d|%d" % [id, s.state.base.hand.hash(), rev]
	if key != _spot_key:
		_spot_key = key
		spot_id = id
		spot_cell = HandSpots.suggest(s, id) if id != "" else HandSpots.NONE
	var shown: bool = spot_id != "" and spot_cell != HandSpots.NONE
	if not shown:
		if _ghost != null:
			_ghost.visible = false
		return
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(spot_id)
	var gkey: String = "%s|%s|%s" % [spot_id, str(spot_cell), TranslationServer.get_locale()]
	if _ghost == null or gkey != _ghost_key:
		_ghost_key = gkey
		_build_ghost(s, sd)
	_ghost.visible = true


func _build_ghost(s: GameSession, sd: DefsHandStations.StationDef) -> void:
	if _ghost != null:
		_ghost.queue_free()
	var pd: DefsFactory3.PartDef = s.defs.factory3.part(sd.machine)
	var size: Vector2 = Vector2(pd.size) * DefsFactory3.CELL_M
	var c: Vector2 = BaseLayout.from_map(Vector2(spot_cell) * DefsFactory3.CELL_M + size * 0.5)
	_ghost_half = Vector3(size.x * 0.5, GHOST_H, size.y * 0.5)
	_ghost = Node3D.new()
	_ghost.name = "SpotGhost"
	_ghost.position = Vector3(c.x, 0.0, c.y)
	add_child(_ghost)
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(size.x * 0.92, GHOST_H, size.y * 0.92)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = GHOST_COLOR
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = Vector3(0.0, GHOST_H * 0.5, 0.0)
	_ghost.add_child(mi)
	_ghost_label = Label3D.new()
	_ghost_label.text = tr(sd.name_key)
	_ghost_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_ghost_label.font_size = 48
	_ghost_label.pixel_size = 0.006
	_ghost_label.outline_size = 12
	_ghost_label.no_depth_test = false
	_ghost_label.position = Vector3(0.0, 1.0, 0.0)
	_ghost.add_child(_ghost_label)


## Mitte der Richtplatz-Marke in Basis-Koordinaten (Tests, Screenshots).
func ghost_center() -> Vector2:
	return Vector2(_ghost.position.x, _ghost.position.z) if _ghost != null else Vector2.INF


# --- Blick ---------------------------------------------------------------------------------


## Nächste Station bzw. der Richtplatz auf dem Blickstrahl (null ohne Treffer).
func target_at(from: Vector3, dir: Vector3) -> Interaction.Target:
	var best: Interaction.Target = null
	for id: String in nodes:
		var t: float = nodes[id].ray_hit(from, dir, REACH_VIEW)
		if t >= 0.0 and (best == null or t < best.distance):
			best = Interaction.Target.of(Interaction.Kind.HAND_STATION, t)
			best.id = id
	if _ghost != null and _ghost.visible and spot_id != "":
		var t: float = Interaction.ray_box(from, dir, _ghost.position, _ghost_half, 0.0)
		if t >= 0.0 and t <= REACH_VIEW and (best == null or t < best.distance):
			best = Interaction.Target.of(Interaction.Kind.HAND_SPOT, t)
			best.id = spot_id
			best.at = Vector2(spot_cell)
	return best


## Station [param id] wird umgerüstet: Ansicht angleichen und die Verwandlung abspielen.
func morph(id: String) -> void:
	sync(true)
	var n: HandStationNode = nodes.get(id)
	if n != null and not n.automated:
		n.set_automated(true, true)

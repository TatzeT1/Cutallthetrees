class_name BaseWorld
extends Node3D
## Basis-Szene (`scenes/base.tscn`, `docs/PLAN_BASIS.md` 4.1 und 4.4, Pakete B7/B8): die Räume der
## Basis aus dem Modul-Kit ([BaseRoomsView]), das Werk ([BaseWorksView]), der Schacht
## ([BaseChuteView]) und das Teleporter-Feld. Die Basis rendert keinen Wald, kein Gelände und
## keinen Himmel. Der Spieler läuft mit demselben [PlayerRig] wie in der Welt, auf ebenem Boden
## mit Raumwänden, Werks-Maschinen ([WallBoxes]) und begehbaren Fundamenten. Koordinaten: Basis-
## Meter, Ursprung (0, 0); Feld (cx, cz) liegt bei x = 2 · cx, z = −2 · cz (wie das Werk).
##
## Stellt sich der Spieler [constant PAD_DWELL_S] Sekunden auf das Teleporter-Feld, meldet die
## Szene [signal pad_triggered]; der [SceneHost] löst daraus den Warp aus. Nach einer Ankunft
## muss der Spieler das Feld erst verlassen, bevor es wieder auslöst. Die Körperlage geht wie in
## der Welt per Befehl `body` an den Kern (Basis-Koordinaten, siehe [member PlayerState.base_pos]).
## Bau-Modus: [method build_space] gibt dem [BuildMode] den ebenen Raumboden.
##
## Seit B9/B10 stehen die festen Stationen ([BaseStations]: Kartentisch, Werkzeugstand, Gym,
## Teleporter-Modell, Hand-Stationen) an ihren festen Plätzen in den Räumen. Der Basis-Rahmen
## ist der des Werks (siehe oben); [BaseLayout] rechnet die Felder der Daten in genau diesen
## Rahmen um. Das Modell des Teleporters ersetzt den Platzhalter unten.

signal pad_triggered

const PAD_RADIUS: float = 1.4
const PAD_DWELL_S: float = 0.5
## Nähe zum Feld, ab der der Hinweis „Teleporter“ erscheint.
const PAD_NEAR: float = 5.0
## Ankunftsplatz vor dem Feld (m westlich der Mitte, Blick in den Raum nach −x).
const ARRIVAL_DIST: float = 7.0
const ARRIVAL_YAW: float = PI * 0.5
## Mindestabstand einer gespeicherten Lage zur Raumwand (m).
const SPAWN_MARGIN: float = 1.0
## Ab dieser Höhe (m unter dem Boden des Obergeschosses) gelten nur dessen Wände.
const UPPER_SWITCH_M: float = 0.8
## Ersatzwert ohne Raumdaten (Tests mit kleinen Daten).
const FALLBACK_PAD: Vector2 = Vector2(8.0, -4.0)
const COLOR_PAD: Color = Color(0.35, 0.9, 1.0)
## Höhe des Lichtstrahls über dem Feld (m).
const BEAM_H: float = 4.0
## Feste Teile, deren Rechteck der Spieler nicht betritt (Schacht). Kartentisch, Werkzeugstand,
## Gym und Hand-Stationen tragen ihre Hindernisse selbst ([BaseStations]).
const SOLID_FIXED: PackedStringArray = ["chute", "roulette_table", "blackjack_table"]

## false: Bewegung ruht (Dialoge, Menüs, Warp).
var input_enabled: bool = true:
	set(v):
		input_enabled = v
		if rig != null:
			rig.controls_enabled = v
## Alle Kollisionsboxen (Räume, feste Teile, Werk), bei Änderungen neu zusammengesetzt.
var walls: PackedFloat32Array = PackedFloat32Array()
var pad_pos: Vector2 = FALLBACK_PAD
## Gewähltes Reiseziel des Teleporters ("" = aktive Welt), vom Kartentisch gesetzt.
var destination: String = ""
var stations: BaseStations = null
var rooms_view: BaseRoomsView = BaseRoomsView.new()
var works_view: BaseWorksView = BaseWorksView.new()
var chute_view: BaseChuteView = BaseChuteView.new()
var look: BaseLook = BaseLook.new()
## Treppe und 1. Obergeschoss (Vorstandsetage, Balkon-Pause).
var upper: UpperFloorView = UpperFloorView.new()
## Außenhaut (Modulbausatz): sichtbar nur bei Außenblick (Balkon, freie Kamera, nahe Fenstern).
var facade: FacadeBuilder = FacadeBuilder.new()

var _pad_t: float = 0.0
var _pad_armed: bool = false
var _clock: float = 0.0
var _arrival: Vector2 = Vector2.INF
var _arrival_yaw: float = ARRIVAL_YAW
var _ring: MeshInstance3D = null
var _space: BuildSpace = null
var _walls_key: String = ""
var _fixed_boxes: PackedFloat32Array = PackedFloat32Array()

@onready var rig: PlayerRig = $PlayerRig
@onready var _world_env: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	var defs: Defs = GameManager.defs
	if defs != null:
		_read_layout(defs)
	look.name = "Look"
	add_child(look)
	look.setup(_world_env, rig)
	rooms_view.stage_set.connect(look.set_stage)
	rooms_view.stage_set.connect(
		func(stage: int, _animate: bool) -> void: works_view.view.parts.set_base_stage(stage)
	)
	rooms_view.name = "Rooms"
	add_child(rooms_view)
	works_view.name = "Works"
	add_child(works_view)
	_build_chute(defs)
	_build_stations(defs)
	if stations == null or stations.teleporter == null:
		_build_teleporter()
	if defs != null:
		upper.setup(defs, rig)
		add_child(upper)
		upper.notice.connect(_on_upper_notice)
		facade.setup(defs)
		add_child(facade)
	rig.wall_source = _walls_near
	rig.floor_source = _floors_near
	rig.set_tool_hidden(true)
	rig.controls_enabled = input_enabled
	_sync()


## Ort für den Bau-Modus: ebener Raumboden, Ursprung 0, Eingabe-Freigabe der Basis.
func build_space() -> BuildSpace:
	if _space == null:
		_space = BuildSpace.new()
		_space.parent = self
		_space.rig = rig
		_space.ground = Callable(works_view, "ground_at")
		_space.input_ok = func() -> bool: return input_enabled
	return _space


## Spieler in den Raum stellen: Lage aus dem Kern (Spielstand, Basis-Merker) oder, nach einem
## Warp ([param arrived]) oder ohne gültige Lage, auf den Ankunftsplatz vor dem Feld. Kamera
## übernehmen, Körperlage ab jetzt jeden Takt melden.
func enter(me: PlayerState, arrived: bool) -> void:
	_sync()
	var pos: Vector2 = arrival_pos()
	var yaw: float = _arrival_yaw
	if not arrived and me != null and _spawn_ok(Vector2(me.x, me.z)):
		pos = Vector2(me.x, me.z)
		yaw = me.yaw
	rig.place(Vector3(pos.x, 0.0, pos.y), yaw, 0.0)
	rig.camera().make_current()
	_pad_t = 0.0
	_pad_armed = not on_pad()
	if not GameManager.ticked.is_connected(report_body):
		GameManager.ticked.connect(report_body)


## Szene verlassen (vor dem Freigeben): letzte Lage melden, Takt-Verbindung lösen.
func leave() -> void:
	if stations != null:
		stations.leave()
	report_body()
	if GameManager.ticked.is_connected(report_body):
		GameManager.ticked.disconnect(report_body)


## Körperlage (Basis-Koordinaten) an den Kern melden.
func report_body() -> void:
	if GameManager.is_running():
		var p: Vector3 = rig.motion.pos
		GameManager.submit(
			GameCommand.body(p.x, p.z, rig.yaw, PackedFloat64Array(), rig.last_sprint)
		)


## Ankunftsplatz vor dem Teleporter-Feld.
func arrival_pos() -> Vector2:
	if _arrival.is_finite():
		return _arrival
	return pad_pos + Vector2(-ARRIVAL_DIST, 0.0)


## Steht der Spieler auf dem Teleporter-Feld?
func on_pad() -> bool:
	return _pad_distance() < PAD_RADIUS


## Ist der Spieler nah genug am Feld für den Hinweis?
func near_pad() -> bool:
	return _pad_distance() < PAD_NEAR


## Ladung des Teleporters (0..1): wie weit die Wartezeit auf dem Feld gelaufen ist.
func pad_charge() -> float:
	return clampf(_pad_t / PAD_DWELL_S, 0.0, 1.0) if on_pad() else 0.0


func _pad_distance() -> float:
	return Vector2(rig.motion.pos.x, rig.motion.pos.z).distance_to(pad_pos)


## Ist [param p] (Basis-Meter) eine gültige Lage im Raum: im freigeschalteten Raum, mit Abstand
## zu den Wänden und nicht im Ursprung (0, 0) (Standardwert neuer Spieler = Hallenecke)?
func _spawn_ok(p: Vector2) -> bool:
	var defs: Defs = GameManager.defs
	if defs == null or not GameManager.is_running() or p == Vector2.ZERO:
		return false
	var rooms: PackedStringArray = GameManager.session.state.base.rooms
	return BaseRooms.spawn_ok(defs.base, rooms, p, SPAWN_MARGIN)


func _read_layout(defs: Defs) -> void:
	if BaseLayout.has(defs.base, BaseLayout.TELEPORTER):
		pad_pos = BaseLayout.center(defs.base, BaseLayout.TELEPORTER)
	_fixed_boxes = PackedFloat32Array()
	for room: DefsBase.RoomDef in defs.base.rooms:
		for f: DefsBase.FixedDef in room.fixed:
			if SOLID_FIXED.has(f.id):
				var w: Rect2 = FactoryWorks.rect_world(
					f.rect.position.x, f.rect.position.y, f.rect.size
				)
				var c: Vector2 = w.get_center()
				WallBoxes.add(_fixed_boxes, c.x, c.y, w.size.x * 0.5, w.size.y * 0.5, 0.0)


## Stationen (B9/B10) an ihren festen Plätzen; ihre Hindernisse landen in [member _fixed_boxes].
func _build_stations(defs: Defs) -> void:
	if defs == null or defs.base.room(defs.base.start_room) == null:
		return
	stations = BaseStations.new()
	add_child(stations)
	stations.setup(self, defs.base, _fixed_boxes)
	if stations.teleporter != null:
		_arrival = stations.arrival_pos
		_arrival_yaw = stations.arrival_yaw


func _build_chute(defs: Defs) -> void:
	if defs == null:
		return
	var r: Rect2i = BaseFixed.fixed_rect(defs.base, BaseFixed.CHUTE)
	if not r.has_area():
		return
	var rect: Rect2 = FactoryWorks.rect_world(r.position.x, r.position.y, r.size)
	var room: DefsBase.RoomDef = BaseLayout.room_of(defs.base, BaseFixed.CHUTE)
	var h: float = float(room.height_cm) * 0.01 if room != null else 8.0
	# Das Modell steht auf der ersten 2 x 2-Fläche (Teil `chute`) und ragt 4 m tief nach −z.
	chute_view.setup(Vector3(rect.position.x + 2.0, 0.0, rect.end.y - 4.0), h)
	add_child(chute_view)


## Räume und Werk mit der Partie abgleichen (je Bild).
func _sync() -> void:
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	rooms_view.refresh(s.defs, s.state)
	works_view.sync(s)
	chute_view.set_stock(ChuteTake.stock(s.defs, s.state))
	chute_view.set_level(s.state.base.tube.level)
	upper.sync(s.state)
	facade.refresh(s.state)
	var key: String = "%d|%d|%d" % [rooms_view.walls.size(), _fixed_boxes.size(), upper.rev]
	var w: FactoryWorks = works_view.works()
	if w != null:
		key += "|%d" % w.map.rev
	if key != _walls_key:
		_walls_key = key
		walls = rooms_view.walls.duplicate()
		walls.append_array(_fixed_boxes)
		walls.append_array(works_view.walls())
		walls.append_array(upper.walls)


func _walls_near(center: Vector3, r: float) -> PackedFloat32Array:
	# Im Obergeschoss gelten nur dessen Wände: die Wände darunter reichen unbegrenzt hoch.
	if upper.open and center.y > upper.level_y() - UPPER_SWITCH_M:
		return WallBoxes.near(upper.walls, Vector2(center.x, center.z), r)
	return WallBoxes.near(walls, Vector2(center.x, center.z), r)


func _floors_near(center: Vector3, r: float) -> PackedFloat32Array:
	var at: Vector2 = Vector2(center.x, center.z)
	var out: PackedFloat32Array = WallBoxes.near_floors(works_view.floors(), at, r)
	out.append_array(WallBoxes.near_floors(upper.floors, at, r))
	return out


## Meldung der Balkon-Pause: über die Hinweiszeile der Stationen.
func _on_upper_notice(key: String) -> void:
	if stations != null:
		stations.notice.emit(key)


func _process(delta: float) -> void:
	_clock += delta
	_sync()
	if on_pad():
		if _pad_armed and input_enabled:
			_pad_t += delta
			if _pad_t >= PAD_DWELL_S:
				_pad_t = 0.0
				_pad_armed = false
				pad_triggered.emit()
	else:
		_pad_armed = true
		_pad_t = 0.0
	if _ring != null:
		var k: float = 1.0 + 0.06 * sin(_clock * 3.0) + _pad_t * 0.4
		_ring.scale = Vector3(k, 1.0, k)


# --- Teleporter (Platzhalter bis B9) --------------------------------------------------------


func _build_teleporter() -> void:
	var glow: StandardMaterial3D = _mat(COLOR_PAD)
	glow.emission_enabled = true
	glow.emission = COLOR_PAD
	glow.emission_energy_multiplier = 1.6
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = PAD_RADIUS
	disc.bottom_radius = PAD_RADIUS
	disc.height = 0.08
	var disc_node: MeshInstance3D = MeshInstance3D.new()
	disc_node.name = "PadDisc"
	disc_node.mesh = disc
	disc_node.material_override = _mat(Color(0.12, 0.16, 0.2))
	disc_node.position = Vector3(pad_pos.x, 0.04, pad_pos.y)
	add_child(disc_node)
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = PAD_RADIUS - 0.14
	ring.outer_radius = PAD_RADIUS
	ring.material = glow
	_ring = MeshInstance3D.new()
	_ring.name = "PadRing"
	_ring.mesh = ring
	_ring.position = Vector3(pad_pos.x, 0.1, pad_pos.y)
	add_child(_ring)
	var beam_mat: StandardMaterial3D = _mat(Color(COLOR_PAD, 0.16))
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var beam: CylinderMesh = CylinderMesh.new()
	beam.top_radius = PAD_RADIUS * 0.85
	beam.bottom_radius = PAD_RADIUS * 0.85
	beam.height = BEAM_H
	beam.cap_top = false
	var beam_node: MeshInstance3D = MeshInstance3D.new()
	beam_node.name = "PadBeam"
	beam_node.mesh = beam
	beam_node.material_override = beam_mat
	beam_node.position = Vector3(pad_pos.x, BEAM_H * 0.5 + 0.08, pad_pos.y)
	add_child(beam_node)
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "PadLight"
	light.light_color = COLOR_PAD
	light.light_energy = 2.0
	light.omni_range = 8.0
	light.position = Vector3(pad_pos.x, 1.2, pad_pos.y)
	add_child(light)


func _mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m

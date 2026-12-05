class_name BaseWorld
extends Node3D
## Basis-Szene (`scenes/base.tscn`, Basis-Umbau B7, `docs/PLAN_BASIS.md` 4.1): ein Graubox-Raum
## mit Teleporter-Feld. Die Basis rendert keinen Wald, kein Gelände und keinen Himmel; Modul-Kit
## und Werk folgen in B8. Seit B9 stehen die Stationen darin ([BaseStations]: Kartentisch,
## Werkzeugstand, Gym, Teleporter-Modell); Größe des Raums und Lage der Stationen kommen aus den
## Daten ([BaseLayout]). Der Spieler läuft mit demselben [PlayerRig] wie in der Welt, aber auf
## ebenem Boden und mit Raumwänden ([WallBoxes]).
##
## Stellt sich der Spieler [constant PAD_DWELL_S] Sekunden auf das Teleporter-Feld, meldet die
## Szene [signal pad_triggered]; der [SceneHost] löst daraus den Warp aus. Nach einer Ankunft
## muss der Spieler das Feld erst verlassen, bevor es wieder auslöst. Die Körperlage geht wie in
## der Welt per Befehl `body` an den Kern (Basis-Koordinaten, siehe [member PlayerState.base_pos]).

signal pad_triggered

## Raum ohne Daten (kleine Test-Daten): halbe Breite, halbe Tiefe, Deckenhöhe und Feld (m).
const DEFAULT_HALF_X: float = 12.0
const DEFAULT_HALF_Z: float = 9.0
const DEFAULT_HEIGHT: float = 4.5
const DEFAULT_PAD_POS: Vector2 = Vector2(0.0, -6.5)
const WALL_T: float = 0.4
const PAD_RADIUS: float = 1.4
const PAD_DWELL_S: float = 0.5
## Nähe zum Feld, ab der der Hinweis „Teleporter“ erscheint.
const PAD_NEAR: float = 5.0
## Ankunftsplatz ohne Teleporter-Station: vor dem Feld, Blick in den Raum.
const ARRIVAL_DIST: float = 3.1
const EDGE_MARGIN: float = 1.0
## Leuchtstoffröhren: Abstand der Lampen (m) und Reichweite.
const LAMP_STEP: Vector2 = Vector2(12.0, 8.0)

## false: Bewegung ruht (Dialoge, Menüs, Warp).
var input_enabled: bool = true:
	set(v):
		input_enabled = v
		if rig != null:
			rig.controls_enabled = v
var walls: PackedFloat32Array = PackedFloat32Array()
## Raum aus den Daten: halbe Breite/Tiefe, Deckenhöhe (m) und Lage des Teleporter-Felds.
var half_x: float = DEFAULT_HALF_X
var half_z: float = DEFAULT_HALF_Z
var height: float = DEFAULT_HEIGHT
var pad_pos: Vector2 = DEFAULT_PAD_POS
## Gewähltes Reiseziel des Teleporters ("" = aktive Welt), vom Kartentisch gesetzt.
var destination: String = ""
var stations: BaseStations = null

var _pad_t: float = 0.0
var _pad_armed: bool = false
var _arrival: Vector2 = Vector2.ZERO
var _arrival_yaw: float = PI

@onready var rig: PlayerRig = $PlayerRig


func _ready() -> void:
	var def: DefsBase.BaseDef = GameManager.defs.base if GameManager.defs != null else null
	_read_room(def)
	_build_room()
	_build_stations(def)
	rig.wall_source = _walls_near
	rig.set_tool_hidden(true)
	rig.controls_enabled = input_enabled


## Spieler in den Raum stellen: Lage aus dem Kern (Spielstand, Basis-Merker) oder, nach einem
## Warp ([param arrived]), auf den Ankunftsplatz vor dem Feld. Kamera übernehmen, Körperlage
## ab jetzt jeden Takt melden.
func enter(me: PlayerState, arrived: bool) -> void:
	var fresh: bool = arrived or me == null
	var pos: Vector2 = _arrival if fresh else Vector2(me.x, me.z)
	var yaw: float = _arrival_yaw if fresh else me.yaw
	pos.x = clampf(pos.x, -half_x + EDGE_MARGIN, half_x - EDGE_MARGIN)
	pos.y = clampf(pos.y, -half_z + EDGE_MARGIN, half_z - EDGE_MARGIN)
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


func _walls_near(center: Vector3, r: float) -> PackedFloat32Array:
	return WallBoxes.near(walls, Vector2(center.x, center.z), r)


func _process(delta: float) -> void:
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


# --- Graubox ------------------------------------------------------------------------------


## Raumgröße und Feld-Lage aus den Daten (Start-Raum, Teleporter-Teil); ohne Daten die Vorgaben.
func _read_room(def: DefsBase.BaseDef) -> void:
	if def == null or def.room(def.start_room) == null:
		_arrival = pad_pos + Vector2(0.0, ARRIVAL_DIST)
		return
	var size: Vector2 = BaseLayout.room_size_m(def)
	half_x = size.x * 0.5
	half_z = size.y * 0.5
	height = float(def.room(def.start_room).height_cm) / 100.0
	if BaseLayout.has(def, BaseLayout.TELEPORTER):
		pad_pos = BaseLayout.center(def, BaseLayout.TELEPORTER)
	_arrival = pad_pos + Vector2(0.0, ARRIVAL_DIST)


func _build_stations(def: DefsBase.BaseDef) -> void:
	if def == null or def.room(def.start_room) == null:
		return
	stations = BaseStations.new()
	add_child(stations)
	stations.setup(self, def, walls)
	if stations.teleporter != null:
		_arrival = stations.arrival_pos
		_arrival_yaw = stations.arrival_yaw


func _build_room() -> void:
	var gray: StandardMaterial3D = _mat(Color(0.55, 0.57, 0.6))
	var dark: StandardMaterial3D = _mat(Color(0.32, 0.34, 0.38))
	var full: Vector3 = Vector3(half_x * 2.0, 0.2, half_z * 2.0)
	_box("Floor", full, Vector3(0.0, -0.1, 0.0), dark)
	_box("Ceiling", full, Vector3(0.0, height + 0.1, 0.0), gray)
	var wall_h: float = height + 0.2
	var mid: float = height * 0.5
	var ox: float = half_x + WALL_T * 0.5
	var oz: float = half_z + WALL_T * 0.5
	var wide: Vector3 = Vector3(half_x * 2.0 + WALL_T * 2.0, wall_h, WALL_T)
	var deep: Vector3 = Vector3(WALL_T, wall_h, half_z * 2.0)
	_box("WallN", wide, Vector3(0.0, mid, -oz), gray)
	_box("WallS", wide, Vector3(0.0, mid, oz), gray)
	_box("WallW", deep, Vector3(-ox, mid, 0.0), gray)
	_box("WallE", deep, Vector3(ox, mid, 0.0), gray)
	WallBoxes.add(walls, 0.0, -oz, half_x + WALL_T, WALL_T * 0.5, 0.0)
	WallBoxes.add(walls, 0.0, oz, half_x + WALL_T, WALL_T * 0.5, 0.0)
	WallBoxes.add(walls, -ox, 0.0, WALL_T * 0.5, half_z, 0.0)
	WallBoxes.add(walls, ox, 0.0, WALL_T * 0.5, half_z, 0.0)
	_build_lane()
	_build_lamps()


## Leitstreifen vom Start in der Raummitte zum Teleporter.
func _build_lane() -> void:
	var lane: StandardMaterial3D = _mat(Color(0.2, 0.55, 0.45))
	var dist: float = pad_pos.length()
	if dist < 0.5:
		return
	var mi: MeshInstance3D = _box("Lane", Vector3(0.8, 0.02, dist), Vector3.ZERO, lane)
	mi.position = Vector3(pad_pos.x * 0.5, 0.01, pad_pos.y * 0.5)
	mi.rotation.y = atan2(-pad_pos.x, -pad_pos.y)


## Lampen unter der Decke im Raster [constant LAMP_STEP] (bei kleinen Räumen eine).
func _build_lamps() -> void:
	var nx: int = maxi(roundi(half_x * 2.0 / LAMP_STEP.x), 1)
	var nz: int = maxi(roundi(half_z * 2.0 / LAMP_STEP.y), 1)
	var single: bool = nx * nz == 1
	var energy: float = 2.2 if single else 1.5
	for ix: int in nx:
		for iz: int in nz:
			var lamp: OmniLight3D = OmniLight3D.new()
			lamp.name = "RoomLight_%d_%d" % [ix, iz]
			var x: float = (float(ix) + 0.5) / float(nx) * half_x * 2.0 - half_x
			var z: float = (float(iz) + 0.5) / float(nz) * half_z * 2.0 - half_z
			lamp.position = Vector3(x, height - 0.6, z)
			lamp.omni_range = 40.0 if single else 22.0
			lamp.light_energy = energy
			lamp.light_color = Color(1.0, 0.96, 0.88)
			add_child(lamp)


func _mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _box(node_name: String, sz: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = sz
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	add_child(mi)
	return mi

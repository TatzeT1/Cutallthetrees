class_name VehiclePlacer
extends Node
## Fabrik-Umbau Paket C (Entscheidung 9): Ein im Laden gekauftes Fahrzeug stellt der Spieler selbst
## ab, wie in Satisfactory. Beim nächsten freien Moment (zu Fuß, kein Dialog, kein Bau-Modus)
## erscheint ein halbtransparenter Ghost des Modells vor dem Spieler: grün, wenn der Platz frei
## ist, rot, wenn nicht ([VehiclePlaceCheck]). **R** dreht, **Linksklick** stellt ab
## (`vehicle_place`, [method GameCommand.place]), **Esc** lässt es am Heimatplatz stehen. Flügler
## bleiben automatisch an der Piste (nur eine Meldung). Nur nach dem Kauf, nicht beim
## Herbeirufen. Kein Spielstand-Feld: Die Instanz steht schon am Heimatplatz
## ([method Fleet.buy]) und wird nur umgesetzt.
##
## Kind von [FleetControl]; erkennt neue Modelle in [member GameState.fleet_owned] beim Signal
## [signal GameManager.purchased]. Die Tasten liest [method _input] (vor dem Fahrzeug-Rad und der
## Spielwelt), solange der Ghost aktiv ist.

## Drehschritt je R (rad, 22,5°).
const ROTATE_STEP: float = PI / 8.0
## Reichweite des Blickstrahls (m) über die erlaubte Reichweite hinaus (roter Ghost am Ende).
const RAY_MAX: float = VehiclePlaceCheck.MAX_REACH + 6.0
const RAY_STEP: float = 0.5
## Ohne Treffer (Blick zum Himmel) steht der Ghost so weit vor dem Spieler (m).
const FALLBACK_DIST: float = 10.0
const COLOR_OK: Color = Color(0.35, 0.95, 0.45, 0.5)
const COLOR_BAD: Color = Color(1.0, 0.3, 0.25, 0.5)
## Höhe (m) der Hilfezeile über dem Ghost.
const LABEL_LIFT: float = 1.2

## Modell, das gerade platziert wird ("" = keins), und die wartenden Modelle.
var active_id: String = ""
var pending: PackedStringArray = []
## Drehung (rad) des Ghosts, Prüfergebnis des letzten Bildes und Ghost-Knoten (Tests).
var yaw: float = 0.0
var last_verdict: VehiclePlaceCheck.Verdict = VehiclePlaceCheck.Verdict.OK
var ghost: Node3D = null
## Feste Zielstelle (Welt-x/z) statt Blickstrahl (Screenshots, Tests); NAN = Blickstrahl.
var aim_override: Vector2 = Vector2(NAN, NAN)

var fleet: FleetControl = null
var world: GameWorld = null
var _known: PackedStringArray = []
var _label: Label3D = null
var _mat: StandardMaterial3D = null
var _target_local: Vector2 = Vector2.ZERO


func setup(p_fleet: FleetControl) -> void:
	fleet = p_fleet
	world = p_fleet.world
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.albedo_color = COLOR_OK
	if GameManager.is_running():
		_known = GameManager.session.state.fleet_owned.duplicate()
	GameManager.purchased.connect(_on_purchased)


func _exit_tree() -> void:
	if GameManager.purchased.is_connected(_on_purchased):
		GameManager.purchased.disconnect(_on_purchased)


## true, solange der Ghost gerade vor dem Spieler steht.
func is_placing() -> bool:
	return active_id != "" and ghost != null and ghost.visible


# --- Kauf erkennen -------------------------------------------------------------------------


func _on_purchased() -> void:
	if not GameManager.is_running():
		return
	var owned: PackedStringArray = GameManager.session.state.fleet_owned
	for id: String in owned:
		if _known.has(id):
			continue
		_known.append(id)
		announce(id)


## Ein neues Modell [param id] ist da: Flügler bleiben an der Piste, alle anderen warten auf den
## Platzier-Modus.
func announce(id: String) -> void:
	var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(id)
	if v == null:
		return
	if v.controller == VehiclePlaceCheck.WING_CONTROLLER:
		fleet.notice.emit("HINT_VEHICLE_WING_STAYS", v.name_key)
		return
	if not pending.has(id) and id != active_id:
		pending.append(id)


# --- Platzier-Modus ------------------------------------------------------------------------


## Beginnt den Platzier-Modus für das besessene Modell [param id] (Ghost vor dem Spieler).
func begin(id: String) -> bool:
	if world == null or not GameManager.is_running():
		return false
	var st: GameState = GameManager.session.state
	var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(id)
	if v == null or not st.fleet_owned.has(id) or v.controller == VehiclePlaceCheck.WING_CONTROLLER:
		return false
	_clear_ghost()
	active_id = id
	var queued: int = pending.find(id)
	if queued >= 0:
		pending.remove_at(queued)
	yaw = world.rig.yaw
	ghost = VehicleModels.build(id)
	ghost.name = "VehicleGhost"
	_tint(ghost)
	world.add_child(ghost)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0009
	_label.font_size = 44
	_label.outline_size = 12
	_label.modulate = Color(1.0, 1.0, 1.0)
	_label.text = tr("VEHICLE_PLACE_HELP")
	ghost.add_child(_label)
	ghost.visible = false
	return true


## Nach dem Abstellen oder Abbrechen: Ghost weg, nächstes wartendes Modell kommt später dran.
func finish() -> void:
	_clear_ghost()
	active_id = ""


## Esc: das Fahrzeug bleibt am Heimatplatz.
func cancel() -> void:
	if active_id == "":
		return
	var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(active_id)
	finish()
	if v != null:
		fleet.notice.emit("HINT_VEHICLE_AT_HOME", v.name_key)


## R: Ghost um [param rad] drehen.
func rotate_by(rad: float) -> void:
	yaw = wrapf(yaw + rad, -PI, PI)


## Linksklick: abstellen, wenn der Platz grün ist; sonst Meldung mit dem Grund. true bei Erfolg.
func confirm() -> bool:
	if active_id == "" or world == null or not GameManager.is_running():
		return false
	_refresh_target()
	if not VehiclePlaceCheck.is_ok(last_verdict):
		var key: String = VehiclePlaceCheck.reason_key(last_verdict)
		if key != "":
			fleet.notice.emit(key, "")
		return false
	var id: String = active_id
	var at: Vector3 = Vector3(_target_local.x, 0.0, _target_local.y)
	var res: CommandResult = GameManager.submit(
		GameCommand.place(id, world.origin.world_x(at), world.origin.world_z(at), yaw)
	)
	if not res.ok:
		return false
	var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(id)
	finish()
	world.fleet_view.sync(GameManager.session.state, GameManager.local_player())
	world.fleet_view.pulse(id)
	if v != null:
		fleet.notice.emit("HINT_VEHICLE_PARKED", v.name_key)
	return true


# --- Bild und Eingabe ----------------------------------------------------------------------


func _process(_delta: float) -> void:
	if world == null or not GameManager.is_running():
		return
	if GameManager.session.state.fleet_owned.size() < _known.size():
		# Anderer Spielstand: nichts mehr abstellen.
		_known = GameManager.session.state.fleet_owned.duplicate()
		pending.clear()
		finish()
		return
	if active_id == "":
		if not pending.is_empty() and _free_moment():
			begin(pending[0])
		return
	var shown: bool = _free_moment()
	if ghost == null:
		return
	ghost.visible = shown
	if shown:
		_update_ghost()


func _input(event: InputEvent) -> void:
	if not is_placing():
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			confirm()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.is_action_pressed("vehicle_wheel", true, true):
			rotate_by(-ROTATE_STEP if (event as InputEventKey).shift_pressed else ROTATE_STEP)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("toggle_menu", false, true):
			cancel()
			get_viewport().set_input_as_handled()


## zu Fuß, am Boden, die Welt nimmt Eingaben an (kein Dialog, keine Karte), kein Bau-Modus.
func _free_moment() -> bool:
	return (
		world.input_enabled
		and not world.rig.in_vehicle()
		and not world.rig.is_flying()
		and not world.rig.motion.parachute
		and not _build_active()
	)


## Bau-Modus aktiv? (Kind der Welt mit dem Skript `BuildMode`, Feld `active`.)
func _build_active() -> bool:
	for c: Node in world.get_children():
		var sc: Script = c.get_script() as Script
		if sc != null and sc.get_global_name() == &"BuildMode":
			var active: Variant = c.get("active")
			return active is bool and (active as bool)
	return false


## Ghost sofort nachführen (Screenshots, Tests).
func update_now() -> void:
	if ghost != null:
		_update_ghost()


func _update_ghost() -> void:
	_refresh_target()
	var wx: float = world.origin.world_x(Vector3(_target_local.x, 0.0, _target_local.y))
	var wz: float = world.origin.world_z(Vector3(_target_local.x, 0.0, _target_local.y))
	var h: float = world.renderer.terrain.height(wx, wz) if world.renderer.terrain != null else 0.0
	ghost.position = world.origin.to_local(wx, h, wz)
	ghost.rotation = Vector3(0.0, yaw, 0.0)
	_mat.albedo_color = COLOR_OK if VehiclePlaceCheck.is_ok(last_verdict) else COLOR_BAD
	_label.position = Vector3(0.0, (ghost.get_meta("height", 2.0) as float) + LABEL_LIFT, 0.0)
	var key: String = VehiclePlaceCheck.reason_key(last_verdict)
	_label.text = tr("VEHICLE_PLACE_HELP") + ("\n" + tr(key) if key != "" else "")


## Zielpunkt (lokal, x/z) und Prüfergebnis neu bestimmen.
func _refresh_target() -> void:
	var feet: Vector3 = world.rig.motion.pos
	if aim_override.is_finite():
		var l: Vector3 = world.origin.to_local(aim_override.x, 0.0, aim_override.y)
		_target_local = Vector2(l.x, l.z)
	else:
		_target_local = _ray_target(feet)
	var v: DefsVehicles.VehicleDef = GameManager.defs.get_vehicle(active_id)
	if v == null:
		last_verdict = VehiclePlaceCheck.Verdict.BLOCKED
		return
	var radius: float = fleet.park_radius(active_id)
	var from: Vector2 = Vector2(feet.x, feet.z)
	var walls: PackedFloat32Array = world.walls_near(
		Vector3(_target_local.x, 0.0, _target_local.y), radius + 8.0
	)
	var probe: VehicleMotion = VehicleMotion.new(v, world.rig.motion.ground)
	var ground_ok: Callable = func(q: Vector2) -> bool: return probe.can_land_at(q.x, q.y)
	last_verdict = VehiclePlaceCheck.verdict(
		v.controller,
		from,
		_target_local,
		radius,
		fleet.trunks_around(_target_local, radius + ParkSpot.MARGIN + 2.0),
		walls,
		ground_ok
	)


## Wo der Blick den Boden trifft (lokal, x/z); ohne Treffer ein Punkt vor dem Spieler.
func _ray_target(feet: Vector3) -> Vector2:
	var cam: Camera3D = world.rig.camera()
	var fwd: Vector3 = world.rig.forward()
	var fallback: Vector2 = Vector2(feet.x, feet.z) + Vector2(fwd.x, fwd.z) * FALLBACK_DIST
	if cam == null or not cam.is_inside_tree():
		return fallback
	var r: Array[Vector3] = world.rig.ray(world.rig.aim_screen_position())
	var o: Vector3 = r[0]
	var d: Vector3 = r[1].normalized()
	if d.y > -0.02:
		return fallback
	var t: float = 0.0
	var terrain: Terrain = world.renderer.terrain
	while t <= RAY_MAX:
		var p: Vector3 = o + d * t
		var wx: float = world.origin.world_x(p)
		var wz: float = world.origin.world_z(p)
		var h: float = terrain.height(wx, wz) if terrain != null else 0.0
		if p.y <= h:
			return Vector2(p.x, p.z)
		t += RAY_STEP
	return fallback


func _tint(root: Node3D) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = _mat
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for n: Node in root.find_children("*", "Light3D", true, false):
		(n as Light3D).visible = false


func _clear_ghost() -> void:
	if ghost != null:
		ghost.queue_free()
		ghost = null
	_label = null

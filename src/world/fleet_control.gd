class_name FleetControl
extends Node
## Fuhrpark-Steuerung der Welt (M5.5 Teil 3, Konzept `docs/FREIE_WELT.md` 2.1–2.4, 3.2): Ein-
## und Aussteigen (E), Landung am Flugfeld bzw. Absprung mit Fallschirm, Fahrzeug anfordern
## (Fahrzeug-Rad, R), Dienstreise (T) zum Basislager oder Feldbüro, Feldbüro mit Hysterese,
## Fahrzeug-Werkzeuge (Schild, Fällkopf, Hängesäge, Abwurf, Laser) und der Motorton. Seit
## Playtest-Runde 2 (Paket A) zielen die Werkzeuge aus der Verfolgerkamera: Reichweite ab dem
## Fahrzeug ([VehicleAim]), Zielmarke am Boden ([AimMarker]); dazu Hupe (H) und die
## Sichtwahl Verfolger/Cockpit (V).
## Ausgelagert aus [GameWorld] (gdlint: höchstens 1.000 Zeilen je Datei); greift auf deren
## Renderer, Rig, Ursprung und Hand-Fällungen zu. Seit M5.6 schreibt sie nie in den Spielstand:
## Sitzplatz und Abstellplatz laufen als Befehle (`vehicle_board`, `vehicle_leave`,
## `vehicle_place`, Weltkoordinaten) über [method GameManager.submit]; Werkzeug-Treffer sind
## Schläge über [method GameWorld.strike_tree]. Das Feldbüro legt der Core fest
## ([method Fleet.update_office]); hier wird nur sein Platz im Gelände gesucht.

## Ein Hinweis für die Hinweiszeile: Übersetzungs-Key und optional ein Name-Key (%s).
signal notice(key: String, arg_key: String)

## Ein-/Aussteigen und Anfordern: Reichweite (m) bis zum Rand des Fahrzeugs.
const ENTER_RANGE: float = 3.0
## Anfordern: Lieferzeit (s) und Abstand vor dem Spieler (m).
const DELIVERY_S: float = 2.0
const DELIVERY_DISTANCE: float = 9.0
## Schild des Bulldozers: Schläge je Sekunde höchstens, Mitte und Halbbreite vor dem Fahrzeug.
const BLADE_RATE: float = 4.0
const BLADE_AHEAD: float = VehicleAim.BLADE_AHEAD
const BLADE_HALF_WIDTH: float = VehicleAim.BLADE_HALF_WIDTH
const BLADE_MIN_SPEED: float = 1.0
## Abwurf und Laser: so weit um den Zielpunkt wird ein stehender Baum gesucht (m).
const AREA_SEARCH: float = VehicleAim.AREA_SEARCH
## Hängesäge: Kreis unter dem Hubschrauber (m).
const SAW_CIRCLE: float = VehicleAim.SAW_CIRCLE
const HOOK_CIRCLE: float = VehicleAim.HOOK_CIRCLE
## Abwurf/Laser: so weit (m) wird der Strahl gegen das Gelände geprüft, darüber gegen die
## gekrümmte Bodenfläche ([method ForestRenderer.ground_hit_distance]).
const TERRAIN_AIM_RANGE: float = 4000.0
## Input-Aktionen (project.godot): Hupe, Sichtwahl.
const ACTION_HORN: String = "horn"
const ACTION_VIEW: String = "toggle_view"
## Feldbüro: Suche nach trockenem, flachem Boden entlang der Hauptstraße (Schritte à m).
const OFFICE_SEARCH_STEPS: int = 16
const OFFICE_SEARCH_STEP: float = 18.0
## Spieler steht so weit neben der Fahrzeugmitte, wenn er aussteigt (links).
const EXIT_SIDE: float = 3.2

var world: GameWorld = null
## Zielmarke am Boden (Verfolgersicht, Fahrzeug-Werkzeug).
var marker: AimMarker = null
## Platzier-Modus nach dem Kauf (Fabrik-Umbau Paket C).
var placer: VehiclePlacer = null
## Fahrzeug, das gerade geliefert wird ("" = keins), und die Restzeit.
var delivering: String = ""
var _delivery_left: float = 0.0
var _blade_acc: float = 0.0
## Zuletzt berechneter Platz des Feldbüros (Anker, Richtung) -> Weltpunkt.
var _office_key: Vector2 = Vector2(-1.0, 0.0)
var _office_spot_cache: Vector2 = Vector2.ZERO


func setup(p_world: GameWorld) -> void:
	world = p_world
	marker = AimMarker.new()
	world.add_child(marker)
	placer = VehiclePlacer.new()
	placer.name = "VehiclePlacer"
	add_child(placer)
	placer.setup(self)


func _state() -> GameState:
	return GameManager.session.state if GameManager.is_running() else null


func _defs() -> Defs:
	return GameManager.defs


# --- Spielstand ---------------------------------------------------------------------------


## Fuhrpark und Feldbüro aus dem Spielstand in die Welt übernehmen (jedes Bild der Synchronisation).
func sync(st: GameState) -> void:
	_update_office(st)
	world.fleet_view.update_base(world.renderer.clear_radius)
	world.fleet_view.sync(st, GameManager.local_player())


## Lage des eigenen Fahrzeugs für die Körpermeldung (Weltmeter x, z, Kurs; leer zu Fuß). Ein
## Flügler in der Luft meldet das nächste Flugfeld: Nach dem Laden steht er dort.
func vehicle_pose() -> PackedFloat64Array:
	var vm: VehicleMotion = world.rig.vehicle
	if vm == null:
		return PackedFloat64Array()
	if vm.mode == VehicleMotion.Mode.WING and vm.airborne:
		var pw: PackedFloat64Array = world.player_world()
		var a: PackedFloat64Array = world.fleet_view.nearest_airfield(pw[0], pw[1])
		return PackedFloat64Array([a[0], a[1], a[2]])
	return PackedFloat64Array(
		[world.origin.world_x(vm.pos), world.origin.world_z(vm.pos), vm.heading]
	)


## Nach dem Laden: Der Spieler saß in der Instanz [param seat] ("" = zu Fuß). Boden- und
## Schwebefahrzeuge stehen dann an seiner Position und er steigt wieder ein; Flügler bleiben
## am Flugfeld, der Spieler steht zu Fuß.
func adopt(st: GameState, seat: String) -> void:
	var inst: VehicleInstance = st.vehicle(seat)
	if inst == null:
		return
	var id: String = inst.model
	GameManager.submit(GameCommand.leave(inst.x, inst.z, inst.yaw))
	var v: DefsVehicles.VehicleDef = _defs().get_vehicle(id)
	if v == null or v.controller == "wing":
		return
	var pw: PackedFloat64Array = world.player_world()
	GameManager.submit(GameCommand.place(id, pw[0], pw[1], world.rig.yaw))
	board(id)


# --- Ein- und Aussteigen ------------------------------------------------------------------


## E: im Fahrzeug aussteigen (bzw. landen/abspringen), sonst ins nächste Fahrzeug einsteigen.
func interact() -> bool:
	if world.rig.in_vehicle():
		return exit_vehicle()
	var id: String = nearby_vehicle()
	return id != "" and board(id)


## Fahrzeug in Reichweite zum Einsteigen ("" = keins); zu Fuß und am Boden.
func nearby_vehicle() -> String:
	if world.rig.in_vehicle() or world.rig.motion.parachute or not GameManager.is_running():
		return ""
	return world.fleet_view.nearest_vehicle(world.rig.motion.pos, ENTER_RANGE)


## Steigt in das besessene Fahrzeug [param id] an seinem Abstellplatz (Flügler starten
## automatisch).
func board(id: String) -> bool:
	var st: GameState = _state()
	if st == null or not Fleet.owns(st, id) or world.rig.in_vehicle():
		return false
	var v: DefsVehicles.VehicleDef = _defs().get_vehicle(id)
	var p: PackedFloat64Array = world.fleet_view.parked_or_default(st, id)
	world.report_body()
	if not GameManager.submit(GameCommand.board(id)).ok:
		return false
	var vm: VehicleMotion = VehicleMotion.new(v, world.rig.motion.ground)
	var local: Vector3 = world.origin.to_local(p[0], 0.0, p[1])
	vm.park(local.x, local.z, p[2])
	if vm.mode == VehicleMotion.Mode.WING:
		vm.start_takeoff()
	world.rig.set_flying(false)
	world.rig.enter_vehicle(id, vm)
	world.fleet_view.sync(st, GameManager.local_player())
	return true


## Für Screenshots und Benchmark: Fahrzeug [param id] geben, an der Spielerposition einsteigen
## und auf die Augenhöhe [param eye_height] über Grund stellen (Schweber und Flügler in der
## Luft), angehalten ([member PlayerRig.vehicle_frozen]). Blick bleibt.
func board_at_pose(id: String, eye_height: float) -> bool:
	var st: GameState = _state()
	if st == null or _defs().get_vehicle(id) == null:
		return false
	if not st.fleet_owned.has(id):
		GameManager.submit(GameCommand.debug("give_vehicle", 0.0, id))
	var yaw: float = world.rig.yaw
	var pitch: float = world.rig.pitch
	var local: Vector3 = world.rig.motion.pos
	var pw: PackedFloat64Array = world.player_world()
	GameManager.submit(GameCommand.place(id, pw[0], pw[1], yaw))
	world.rig.set_flying(false)
	if not board(id):
		return false
	var vm: VehicleMotion = world.rig.vehicle
	if vm.mode == VehicleMotion.Mode.DRIVE:
		# Paket Q (H8): Bodenfahrzeuge auf den nächsten freien Platz (nicht in einen Stamm).
		var spot: Vector3 = free_spot(
			id, local, Vector3(-sin(yaw), 0.0, -cos(yaw)), 1.5, null, true
		)
		local = Vector3(spot.x, local.y, spot.z)
	vm.park(local.x, local.z, yaw)
	if vm.mode != VehicleMotion.Mode.DRIVE and eye_height > ViewEnvelope.EYE_HEIGHT + 0.5:
		vm.pos.y = vm.surface_at(local.x, local.z) + eye_height - ViewEnvelope.EYE_HEIGHT
		vm.airborne = true
		vm.takeoff_left = 0.0
		vm.speed = vm.v_max() * 0.6
	world.rig.vehicle_frozen = true
	world.rig.place_vehicle()
	world.rig.set_look(yaw, pitch)
	return true


## Aussteigen: Bodenfahrzeuge langsam, Schweber gelandet; Flügler landen am nahen Flugfeld
## oder der Spieler springt mit dem Fallschirm ab (das Flugzeug fliegt allein zurück).
func exit_vehicle() -> bool:
	var vm: VehicleMotion = world.rig.vehicle
	var st: GameState = _state()
	if vm == null or st == null:
		return false
	var vid: String = world.rig.vehicle_id
	if vm.mode == VehicleMotion.Mode.WING:
		var pw: PackedFloat64Array = world.player_world()
		var a: PackedFloat64Array = world.fleet_view.nearest_airfield(pw[0], pw[1])
		GameManager.submit(GameCommand.leave(a[0], a[1], a[2]))
		if vm.airborne and a[3] > FleetView.LANDING_RANGE:
			world.rig.bail_out()
			notice.emit("HINT_BAIL_OUT", "")
		else:
			var slot: Vector3 = world.origin.to_local(a[0], 0.0, a[1])
			vm.park(slot.x, slot.z, a[2])
			_step_out(vm)
			notice.emit("HINT_LANDED_AIRFIELD", "")
		world.fleet_view.sync(st, GameManager.local_player())
		world.fleet_view.pulse(vid)
		return true
	if not vm.can_exit():
		notice.emit(
			"HINT_LAND_FIRST" if vm.mode == VehicleMotion.Mode.HOVER else "HINT_STOP_FIRST", ""
		)
		return false
	GameManager.submit(
		GameCommand.leave(world.origin.world_x(vm.pos), world.origin.world_z(vm.pos), vm.heading)
	)
	_step_out(vm)
	world.fleet_view.sync(st, GameManager.local_player())
	world.fleet_view.pulse(vid)
	return true


## Ohne Prüfung aussteigen (Teleport, Laden): Das Fahrzeug bleibt, wo es ist (Flügler am
## nächsten Flugfeld).
func leave_vehicle() -> void:
	var st: GameState = _state()
	if not world.rig.in_vehicle():
		return
	if st != null:
		var p: PackedFloat64Array = vehicle_pose()
		GameManager.submit(GameCommand.leave(p[0], p[1], p[2]))
	world.rig.exit_vehicle(world.rig.motion.pos, world.rig.yaw)
	if st != null:
		world.fleet_view.sync(st, GameManager.local_player())


## Den Spieler links neben das Fahrzeug stellen (Blick in Fahrtrichtung).
func _step_out(vm: VehicleMotion) -> void:
	var right: Vector3 = Vector3(cos(vm.heading), 0.0, -sin(vm.heading))
	var node: Node3D = world.fleet_view.node_of(world.rig.vehicle_id)
	var half: float = 1.5
	if node != null:
		half = minf((node.get_meta("length", 3.0) as float) * 0.25, 9.0)
	var fwd: Vector3 = Vector3(sin(vm.heading), 0.0, cos(vm.heading))
	var off: float = EXIT_SIDE + half
	var walls: PackedFloat32Array = world.walls_near(vm.pos, off * 2.0 + 2.0)
	var stand: Vector3 = vm.pos - right * off
	# Links, dann rechts, hinten, vorn: der erste Platz ohne Wand (Spieler-Radius 0,4 m).
	for cand: Vector3 in [
		vm.pos - right * off, vm.pos + right * off, vm.pos - fwd * off, vm.pos + fwd * off
	]:
		if not WallBoxes.hits(walls, Vector2(cand.x, cand.z), 0.4):
			stand = cand
			break
	world.rig.exit_vehicle(Vector3(stand.x, 0.0, stand.z), vm.heading)
	world.rig.move(PlayerMotion.Intent.new(), 1e-3)


# --- Anfordern und Dienstreise ------------------------------------------------------------


## true, solange der Spieler am Boden ist (Dienstreise und Anfordern möglich).
func on_ground() -> bool:
	if world.rig.motion.parachute or world.rig.is_flying():
		return false
	return not world.rig.in_vehicle() or world.rig.vehicle.is_landed()


## Fahrzeug-Rad: [param id] anfordern. Bodenfahrzeuge und Schweber werden in
## [constant DELIVERY_S] s vor den Spieler gestellt ([param immediate]: sofort), Flügler
## stehen nur an Flugfeldern: der Spieler reist zum nächsten.
func request_vehicle(id: String, immediate: bool = false) -> bool:
	var st: GameState = _state()
	if st == null or not Fleet.owns(st, id):
		return false
	if not on_ground():
		notice.emit("HINT_NO_TRAVEL_IN_FLIGHT", "")
		return false
	if world.rig.in_vehicle():
		if world.rig.vehicle_id == id:
			return true
		if not exit_vehicle():
			return false
	var v: DefsVehicles.VehicleDef = _defs().get_vehicle(id)
	if v.controller == "wing":
		var pw: PackedFloat64Array = world.player_world()
		var a: PackedFloat64Array = world.fleet_view.nearest_airfield(pw[0], pw[1])
		GameManager.submit(GameCommand.place(id, a[0], a[1], a[2]))
		var side: Vector2 = Vector2(cos(a[2]), -sin(a[2])) * -(EXIT_SIDE + 8.0)
		world.teleport(a[0] + side.x, a[1] + side.y, a[2])
		world.fleet_view.sync(st, GameManager.local_player())
		notice.emit("HINT_VEHICLE_AT_AIRFIELD", v.name_key)
		return true
	delivering = id
	_delivery_left = 0.0 if immediate else DELIVERY_S
	notice.emit("HINT_VEHICLE_DELIVERED", v.name_key)
	if immediate:
		_deliver()
	return true


func _deliver() -> void:
	var st: GameState = _state()
	var id: String = delivering
	delivering = ""
	if st == null or id == "":
		return
	var v: DefsVehicles.VehicleDef = _defs().get_vehicle(id)
	var test: VehicleMotion = VehicleMotion.new(v, world.rig.motion.ground)
	var fwd: Vector3 = world.rig.forward()
	# Paket Q (H8): frei von Stämmen, Gebäuden, Maschinen und anderen Fahrzeugen, sonst stand
	# das Fahrzeug mitten in einem Baum oder einer Maschine.
	var best: Vector3 = free_spot(id, world.rig.motion.pos, fwd, DELIVERY_DISTANCE, test)
	GameManager.submit(
		GameCommand.place(id, world.origin.world_x(best), world.origin.world_z(best), world.rig.yaw)
	)
	world.fleet_view.sync(st, GameManager.local_player())
	world.fleet_view.pulse(id)


## Freier Platz (lokal) für das Fahrzeug [param id] nahe [param from] in Richtung [param fwd]
## im Abstand [param dist] ([ParkSpot]); ohne freien Platz der Wunschpunkt. [param test]
## (optional): Bodenprüfung ([method VehicleMotion.can_land_at]); [param try_from]: zuerst
## [param from] selbst, und ohne freien Platz bleibt es dort (Einsteigen an Ort und Stelle).
func free_spot(
	id: String,
	from: Vector3,
	fwd: Vector3,
	dist: float,
	test: VehicleMotion = null,
	try_from: bool = false
) -> Vector3:
	var radius: float = park_radius(id)
	var trunks_at: Callable = trunks_around
	var ground_ok: Callable = Callable()
	if test != null:
		ground_ok = func(q: Vector2) -> bool: return test.can_land_at(q.x, q.y)
	var walls: PackedFloat32Array = world.walls_near(from, dist * 6.0 + radius)
	var f2: Vector2 = Vector2(fwd.x, fwd.z)
	var p: Vector2 = ParkSpot.find(
		Vector2(from.x, from.z), f2, dist, radius, trunks_at, walls, ground_ok, try_from
	)
	if p.x == INF:
		# Kein freier Platz: Einsteigen an Ort und Stelle bleibt an [param from], die Lieferung
		# steht am Wunschpunkt vor dem Spieler.
		if try_from:
			return Vector3(from.x, 0.0, from.z)
		var ahead: Vector3 = from + fwd * dist
		return Vector3(ahead.x, 0.0, ahead.z)
	return Vector3(p.x, 0.0, p.y)


## Stehende Stämme im Umkreis [param r] um den lokalen Punkt [param q] (x, z) als
## Vector3(x, z, Radius), lokale Koordinaten ([ParkSpot], [VehiclePlaceCheck]).
func trunks_around(q: Vector2, r: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var streamer: ForestStreamer = world.renderer.streamer
	var c: Vector3 = Vector3(q.x, 0.0, q.y)
	for t: ForestCells.TreeInfo in world.renderer.cells.trees_in_radius(
		world.origin.world_x(c), world.origin.world_z(c), r, streamer.is_standing
	):
		var l: Vector3 = streamer.local_of(t)
		out.append(Vector3(l.x, l.z, t.trunk_radius()))
	return out


## Kreisradius (m) des Abstellplatzes für Fahrzeug [param id] (wie in [method free_spot]).
func park_radius(id: String) -> float:
	var radius: float = VehicleMotion.DRIVE_RADIUS
	var node: Node3D = world.fleet_view.node_of(id)
	if node != null:
		radius = maxf(radius, minf((node.get_meta("length", 3.0) as float) * 0.42, 5.0))
	return radius


## Dienstreise (T): "base" oder "office". Nicht im Flug; aus einem Bodenfahrzeug steigt der
## Spieler vorher aus (es bleibt stehen und lässt sich anfordern).
func fast_travel(dest: String) -> bool:
	var st: GameState = _state()
	if st == null:
		return false
	if not on_ground():
		notice.emit("HINT_NO_TRAVEL_IN_FLIGHT", "")
		return false
	var target: Vector3 = Vector3.ZERO
	match dest:
		"base":
			# Ziel „Landepad“ (Paket B11): der Ankunftsplatz auf dem Pad.
			var t: DefsTube.TubeDef = GameManager.defs.tube
			target = Vector3(t.arrival_at.x, t.arrival_at.y, t.arrival_yaw)
		"office":
			var o: Vector2 = world.fleet_view.office_position()
			if is_nan(o.x):
				notice.emit("FAST_TRAVEL_OFFICE_NONE", "")
				return false
			var away: Vector2 = o.normalized() if o.length() > 1.0 else Vector2(1.0, 0.0)
			var side: Vector2 = Vector2(away.y, -away.x)
			var stand: Vector2 = o - side * 7.0
			target = Vector3(stand.x, stand.y, atan2(-away.x, -away.y))
		_:
			return false
	if world.rig.in_vehicle() and not exit_vehicle():
		return false
	world.teleport(target.x, target.y, target.z)
	world.sync(true)
	return true


## Feldbüro vorhanden?
func has_office() -> bool:
	return not is_nan(world.fleet_view.office_position().x)


## Feldbüro an den Platz, den der Core festgelegt hat (Anker und Richtung im Spielstand).
func _update_office(st: GameState) -> void:
	if st.field_office_rho <= 0.0:
		world.fleet_view.set_office(Vector2(NAN, NAN), 0.0)
		return
	var key: Vector2 = Vector2(st.field_office_rho, st.field_office_angle)
	if key != _office_key:
		_office_key = key
		_office_spot_cache = _office_spot(st.field_office_rho, st.field_office_angle)
	var spot: Vector2 = _office_spot_cache
	world.fleet_view.set_office(
		spot, atan2(-cos(st.field_office_angle), -sin(st.field_office_angle))
	)


## Trockener, flacher Platz für das Feldbüro auf der Hauptstraße, ab 0,9 · ρ zur Mitte hin.
func _office_spot(anchor: float, angle: float) -> Vector2:
	var dir: Vector2 = Vector2(cos(angle), sin(angle))
	var t: Terrain = world.renderer.terrain
	var first: Vector2 = Fleet.office_position(anchor, angle)
	for k: int in OFFICE_SEARCH_STEPS:
		var p: Vector2 = first - dir * OFFICE_SEARCH_STEP * float(k)
		if p.length() < 50.0:
			break
		if t.water_depth(p.x, p.y) <= 0.0 and t.slope_deg(p.x, p.y) <= 12.0:
			return p
	return first


# --- Fahrzeug-Werkzeuge -------------------------------------------------------------------


## Linksklick im Fahrzeug (Konzept 3.2). true, wenn etwas gefällt wurde.
func use_tool() -> bool:
	var vm: VehicleMotion = world.rig.vehicle
	var st: GameState = _state()
	if vm == null or st == null:
		return false
	var v: DefsVehicles.VehicleDef = vm.def
	if v.tool == "none" or v.tool == "blade":
		notice.emit(
			"HINT_VEHICLE_TOOL_AUTO" if v.tool == "blade" else "HINT_VEHICLE_NO_TOOL_AT_ALL", ""
		)
		return false
	var r: Array[Vector3] = world.rig.ray(world.rig.aim_screen_position())
	return _use_tool_on(vm, r[0], r[1].normalized())


## Zusätzliche Strahl-Länge, weil die Verfolgerkamera hinter dem Fahrzeug steht (m).
func aim_extra() -> float:
	return world.rig.chase.distance + 2.0 if world.rig.chase_on else 0.0


func _use_tool_on(vm: VehicleMotion, from: Vector3, dir: Vector3) -> bool:
	var v: DefsVehicles.VehicleDef = vm.def
	if v.tool == "grapple":
		world.rig.swing_vehicle_tool()
		var pick: ForestRenderer.Pick = world.renderer.pick(from, dir, v.tool_reach + aim_extra())
		if (
			pick.kind != ForestRenderer.PickKind.TREE
			or not VehicleAim.in_reach(v.tool, v.tool_reach, vm.pos, 0.0, pick.point)
		):
			return world.strike_empty()
		return world.strike_tree(pick.tree, vm.pos, pick.point, ToolSwing.Kind.HARVESTER)
	if v.tool == "hanging_saw" or v.tool == "hook":
		if vm.height_agl() > v.tool_reach:
			notice.emit(
				"HINT_SAW_TOO_HIGH" if v.tool == "hanging_saw" else "HINT_HOOK_TOO_HIGH", ""
			)
			return false
		if v.tool == "hook":
			world.rig.swing_vehicle_tool()
		var circle: float = SAW_CIRCLE if v.tool == "hanging_saw" else HOOK_CIRCLE
		return _strike_area(world.origin.world_x(vm.pos), world.origin.world_z(vm.pos), circle)
	world.rig.swing_tool()
	var at: Vector3 = aim_ground(vm, from, dir)
	if not VehicleAim.in_reach(v.tool, v.tool_reach, vm.pos, vm.height_agl(), at):
		notice.emit("HINT_OUT_OF_RANGE", "")
		return false
	return _strike_area(world.origin.world_x(at), world.origin.world_z(at), AREA_SEARCH)


## Treffpunkt des Strahls am Boden (Gelände bzw. Wasser; weit weg die gekrümmte Bodenfläche);
## NAN, wenn er den Boden nicht trifft.
func aim_ground(vm: VehicleMotion, from: Vector3, dir: Vector3) -> Vector3:
	var reach: float = vm.def.tool_reach + vm.height_agl() + aim_extra()
	var d: float = VehicleAim.ray_surface_hit(
		from, dir, minf(reach, TERRAIN_AIM_RANGE), vm.surface_at
	)
	if d < 0.0:
		d = ForestRenderer.ground_hit_distance(from, dir)
	if d < 0.0:
		return Vector3(NAN, NAN, NAN)
	return from + dir * d


## Schlag auf den stehenden Baum nächst (wx, wz) im Umkreis [param search] (Schneise ab
## [constant HandFelled.SWATH_MIN_TREES] Bäumen je Schlag).
func _strike_area(wx: float, wz: float, search: float) -> bool:
	var cells: ForestCells = world.renderer.cells
	var trees: Array[ForestCells.TreeInfo] = cells.trees_in_radius(
		wx, wz, search, world.renderer.streamer.is_standing
	)
	if trees.is_empty():
		return world.strike_empty()
	var t: ForestCells.TreeInfo = trees[0]
	var base: Vector3 = world.renderer.streamer.local_of(t)
	var from: Vector3 = world.rig.camera().global_position
	return world.strike_tree(t, from, base + Vector3.UP * 2.0, ToolSwing.Kind.TABLET)


## true, wenn das Räumschild arbeitet (Bulldozer mit Klick-Upgrade): Bäume blockieren nicht.
func blade_active() -> bool:
	var vm: VehicleMotion = world.rig.vehicle
	var st: GameState = _state()
	return vm != null and st != null and vm.def.tool == "blade" and Fleet.has_tool(st, vm.def)


## Schild des Bulldozers: fällt beim Fahren, was es berührt (höchstens [constant BLADE_RATE]
## Schläge je Sekunde). Ohne Werkzeug blockieren die Stämme.
func _process_blade(delta: float) -> void:
	var vm: VehicleMotion = world.rig.vehicle
	if not blade_active():
		_blade_acc = 0.0
		return
	_blade_acc = minf(_blade_acc + delta, 1.0)
	if absf(vm.speed) < BLADE_MIN_SPEED:
		return
	var period: float = 1.0 / BLADE_RATE
	if _blade_acc < period or not world.input_enabled:
		return
	var front: Vector3 = vm.pos + vm.forward() * BLADE_AHEAD * signf(vm.speed)
	var trees: Array[ForestCells.TreeInfo] = world.renderer.cells.trees_in_radius(
		world.origin.world_x(front),
		world.origin.world_z(front),
		BLADE_HALF_WIDTH,
		world.renderer.streamer.is_standing
	)
	if trees.is_empty():
		return
	_blade_acc -= period
	var t: ForestCells.TreeInfo = trees[0]
	var base: Vector3 = world.renderer.streamer.local_of(t)
	world.strike_tree(t, vm.pos + Vector3.UP * 2.0, base + Vector3.UP, ToolSwing.Kind.HARVESTER)


# --- Bild ---------------------------------------------------------------------------------


func _process(delta: float) -> void:
	if world == null:
		return
	if delivering != "":
		_delivery_left -= delta
		if _delivery_left <= 0.0:
			_deliver()
	_process_blade(delta)
	var vm: VehicleMotion = world.rig.vehicle
	if vm != null:
		AudioManager.set_engine(
			AudioCues.engine_for(world.rig.vehicle_id),
			vm.gas,
			vm.throttle,
			vm.ground_speed(),
			vm.is_landed()
		)
	else:
		AudioManager.set_engine("", 0.0)
	update_marker()


## Zielmarke des Fahrzeug-Werkzeugs (nur Verfolgersicht, nur mit gekauftem Werkzeug).
func update_marker() -> void:
	var vm: VehicleMotion = world.rig.vehicle
	var st: GameState = _state()
	var m: VehicleAim.Marker = VehicleAim.Marker.new()
	if (
		vm != null
		and st != null
		and world.rig.chase_on
		and world.input_enabled
		and Fleet.has_tool(st, vm.def)
	):
		var r: Array[Vector3] = world.rig.ray(world.rig.aim_screen_position())
		var from: Vector3 = r[0]
		var dir: Vector3 = r[1].normalized()
		var hit: Vector3 = Vector3(NAN, NAN, NAN)
		if vm.def.tool == "grapple":
			var pick: ForestRenderer.Pick = world.renderer.pick(
				from, dir, vm.def.tool_reach + aim_extra()
			)
			if pick.kind == ForestRenderer.PickKind.TREE:
				hit = Vector3(pick.point.x, vm.surface_at(pick.point.x, pick.point.z), pick.point.z)
			else:
				hit = aim_ground(vm, from, dir)
		elif vm.def.tool == "drop":
			hit = aim_ground(vm, from, dir)
		var cam_d: float = from.distance_to(hit) if not is_nan(hit.x) else 0.0
		m = VehicleAim.marker(
			vm.def.tool,
			vm.def.tool_reach,
			vm.pos,
			vm.heading,
			vm.height_agl(),
			hit,
			vm.surface_at(vm.pos.x, vm.pos.z),
			cam_d
		)
	marker.show_marker(m, vm.heading if vm != null else 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if world == null or not world.input_enabled or not world.rig.in_vehicle():
		return
	if InputMap.has_action(ACTION_HORN) and event.is_action_pressed(ACTION_HORN, false, true):
		AudioManager.horn()
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(ACTION_VIEW) and event.is_action_pressed(ACTION_VIEW, false, true):
		world.rig.toggle_view()
		get_viewport().set_input_as_handled()


## Steuerungsart für die Hinweiszeile: "walk", "parachute", "drive", "hover" oder "wing".
func control_mode() -> String:
	if world.rig.in_vehicle():
		return world.rig.vehicle.def.controller
	if world.rig.motion.parachute:
		return "parachute"
	return "walk"

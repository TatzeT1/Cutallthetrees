extends GutTest
## Fuhrpark in der Hauptszene (M5.5 Teil 3): Basislager mit abgestellten Fahrzeugen,
## Ein-/Aussteigen (E), Fahren, Schweben bis zur Gipfelhöhe, Landen, Fahrzeug-Werkzeuge
## (Hängesäge, Schild), Start der Flügler mit Absprung am Fallschirm, Anfordern,
## Dienstreise, Feldbüro, Autopilot im Menü und Spielstand im Fahrzeug.

const MAIN: PackedScene = preload("res://scenes/main.tscn")
const DT: float = 1.0 / 30.0

var main: Node
var world: GameWorld


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	main = MAIN.instantiate()
	add_child(main)
	world = main.get_node("World") as GameWorld
	await get_tree().process_frame


func after_each() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()


func _state() -> GameState:
	return GameManager.session.state


func _give(ids: PackedStringArray) -> void:
	for id: String in ids:
		GameManager.submit(GameCommand.debug("give_vehicle", 0.0, id))
	world.sync(true)


## Abstellplatz der eigenen Instanz von [param id] (Weltmeter x, z, Kurs).
func _parked(id: String) -> PackedFloat64Array:
	return Fleet.instance_of(_state(), GameManager.local_player(), id).pose()


func _intent(move: Vector2 = Vector2.ZERO, vertical: float = 0.0) -> PlayerMotion.Intent:
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = move
	it.vertical = vertical
	return it


func _run(it: PlayerMotion.Intent, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		world.rig.move(it, DT)


## Stellt den Spieler neben das abgestellte Fahrzeug [param id].
func _stand_next_to(id: String) -> void:
	var node: Node3D = world.fleet_view.node_of(id)
	assert_not_null(node, id + " steht in der Welt")
	var half: float = (node.get_meta("length", 4.0) as float) * 0.5
	var p: Vector3 = node.position + Vector3(half + 1.0, 0.0, 0.0)
	world.rig.place(Vector3(p.x, 0.0, p.z), world.rig.yaw)


func test_base_camp_shows_parked_vehicles_and_hint() -> void:
	var runway: Node3D = world.fleet_view.get_node_or_null("BaseCamp/Runway") as Node3D
	assert_not_null(runway, "Flugfeld am Basislager")
	assert_false(runway.visible, "im Wald noch kein Flugfeld")
	_state().felled = 2.0e5
	_give(["pickup", "helicopter", "small_plane"])
	assert_true(runway.visible, "auf gerodeter Fläche")
	for id: String in ["pickup", "helicopter", "small_plane"]:
		var n: Node3D = world.fleet_view.node_of(id)
		assert_not_null(n)
		assert_true(n.visible)
		assert_gt(VehicleModels.triangle_count(n), 100, id + " hat ein Modell")
	var plane: PackedFloat64Array = world.fleet_view.home_slot("small_plane")
	var air: PackedFloat64Array = world.fleet_view.nearest_airfield(plane[0], plane[1])
	assert_almost_eq(air[3], 0.0, 0.01, "Flügler stehen am Flugfeld")
	assert_eq(world.fleet.nearby_vehicle(), "", "zu weit weg")
	_stand_next_to("pickup")
	assert_eq(world.fleet.nearby_vehicle(), "pickup")
	world.interact.probe()
	await get_tree().process_frame
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	# Playtest-Runde 2: Der Hinweis steht neben dem Fadenkreuz ([InteractPrompt]).
	assert_string_contains(
		hud.interaction_text(), tr("VEH_PICKUP_NAME"), "Hinweis „E – Einsteigen“ am Fadenkreuz"
	)


func test_pickup_enter_drive_exit() -> void:
	_state().felled = 2.0e5
	_give(["pickup"])
	_stand_next_to("pickup")
	assert_true(world.fleet.interact(), "E: einsteigen")
	assert_true(world.rig.in_vehicle())
	assert_eq(world.rig.vehicle_id, "pickup")
	# Playtest-Runde 2, Paket A: Verfolgerkamera statt Cockpitrahmen.
	assert_true(world.rig.chase_on, "Verfolgerkamera")
	assert_eq(world.rig.cockpit_name(), "", "kein Cockpitrahmen")
	assert_eq(world.rig.shown_frame_name(), "", "Werkzeug weg")
	assert_false(world.fleet_view.node_of("pickup").visible, "abgestelltes Modell versteckt")
	assert_not_null(world.rig.driven, "eigenes Fahrzeug von außen sichtbar")
	assert_eq(world.fleet.control_mode(), "drive")
	var start: Vector3 = world.rig.motion.pos
	_run(_intent(Vector2(0.0, 1.0)), 3.0)
	assert_gt(world.rig.motion.pos.distance_to(start), 20.0, "fährt")
	assert_false(world.fleet.exit_vehicle(), "erst anhalten")
	var brake: PlayerMotion.Intent = _intent()
	brake.jump = true
	_run(brake, 2.0)
	assert_true(world.fleet.interact(), "E: aussteigen")
	assert_false(world.rig.in_vehicle())
	assert_true(world.fleet_view.node_of("pickup").visible)
	var parked: PackedFloat64Array = _parked("pickup")
	assert_gt(Vector2(parked[0], parked[1]).length(), 15.0, "steht, wo er ausstieg")
	assert_lt(world.rig.motion.pos.distance_to(world.fleet_view.node_of("pickup").position), 8.0)
	assert_ne(world.rig.shown_frame_name(), "", "Werkzeug wieder in der Hand")
	assert_null(world.rig.driven, "Fahrzeug-Ansicht abgebaut")
	assert_false(world.rig.camera().top_level, "Kamera wieder am Kopf")


## Playtest-Runde 2, Paket A: Verfolgerkamera schräg hinten oben, Spielfigur am Fahrersitz,
## Räder/Lenkung animiert, Kamera zieht nach, V schaltet aufs Cockpit, H hupt.
func test_chase_camera_follows_pickup() -> void:
	_state().felled = 2.0e5
	_give(["pickup"])
	assert_true(world.fleet.board("pickup"))
	var dv: DrivenVehicle = world.rig.driven
	assert_not_null(dv)
	assert_true(dv.visible)
	assert_eq(dv.figures.size(), 1, "Fahrer sitzt")
	var fig: Node3D = dv.figures[0]
	var laborer: Node3D = fig.find_child("outfit_day_laborer", true, false) as Node3D
	assert_true(laborer.visible, "Outfit Tagelöhner")
	var foreman: Node3D = fig.find_child("outfit_foreman", true, false) as Node3D
	assert_false(foreman.visible)
	var silhouette: Node3D = dv.model.find_child("driver", true, false) as Node3D
	assert_false(silhouette.visible, "eingebaute Silhouette aus")
	var cam: Camera3D = world.rig.camera()
	var vm: VehicleMotion = world.rig.vehicle
	var back: Vector3 = cam.global_position - vm.pos
	assert_gt(back.dot(-vm.forward()), 4.0, "Kamera hinter dem Fahrzeug")
	assert_gt(back.y, 1.5, "und darüber")
	# Fahren und lenken: Räder drehen, Vorderräder schlagen ein.
	_run(_intent(Vector2(0.6, 1.0)), 1.5)
	assert_eq(dv.main_animation(), "Drive", "Räder drehen")
	assert_gt(dv.main_rate(), 0.5)
	assert_gt(dv.steer_position(), 0.55, "rechts eingeschlagen")
	back = cam.global_position - vm.pos
	assert_gt(Vector2(back.x, back.z).length(), 4.0, "Kamera folgt")
	assert_lt(Vector2(back.x, back.z).length(), world.rig.chase.base_distance() * 1.4)
	# V: Cockpit (optional) und zurück.
	world.rig.toggle_view()
	assert_false(world.rig.chase_on)
	assert_ne(world.rig.cockpit_name(), "", "Cockpitrahmen")
	assert_false(dv.visible, "Außenmodell im Cockpit aus")
	world.rig.toggle_view()
	assert_true(world.rig.chase_on)
	assert_eq(world.rig.cockpit_name(), "")
	# H: Hupe.
	watch_signals(AudioManager)
	AudioManager.horn()
	assert_signal_emitted_with_parameters(AudioManager, "cue_played", [AudioCues.HORN])


## Fahrzeug-Werkzeuge bleiben in der Verfolgersicht zielbar: Zielmarke am Boden, Reichweite ab
## dem Fahrzeug (Fällkopf des Harvesters greift den Baum vor dem Fahrzeug).
func test_tools_aim_from_chase_camera() -> void:
	_give(["harvester"])
	_state().upgrades["p4_click"] = true
	var f: PackedFloat64Array = world.front_position()
	GameManager.submit(GameCommand.place("harvester", f[0], f[1], f[2]))
	world.sync(true)
	assert_true(world.fleet.board("harvester"))
	assert_true(world.rig.chase_on)
	world.fleet.update_marker()
	var m: VehicleAim.Marker = world.fleet.marker.shown
	assert_eq(m.shape, VehicleAim.Shape.RING, "Zielmarke des Fällkopfs")
	assert_true(world.fleet.marker.visible)
	assert_gt(world.reach(), world.rig.vehicle.def.tool_reach, "Strahl reicht über die Kamera")
	world.rig.toggle_view()
	world.fleet.update_marker()
	assert_false(world.fleet.marker.visible, "im Cockpit keine Marke")


func test_helicopter_ceiling_saw_landing() -> void:
	_give(["helicopter"])
	assert_true(world.fleet.board("helicopter"))
	assert_eq(world.fleet.control_mode(), "hover")
	_run(_intent(Vector2.ZERO, 1.0), 4.0)
	var vm: VehicleMotion = world.rig.vehicle
	assert_gt(vm.height_agl(), 10.0, "steigt")
	assert_false(world.fleet.exit_vehicle(), "in der Luft kein Aussteigen")
	assert_false(world.use_tool(), "ohne p5_click keine Hängesäge")
	_state().upgrades["p5_click"] = true
	# Über den Wald fliegen (nach −Z), tief genug für die Hängesäge.
	_run(_intent(Vector2(0.0, 1.0), 0.0), 6.0)
	while vm.height_agl() > 30.0:
		world.rig.move(_intent(Vector2.ZERO, -1.0), DT)
	var felled: float = _state().felled
	var hits: int = 0
	for _i: int in 10:
		if world.use_tool():
			hits += 1
	assert_gt(hits, 0, "Hängesäge trifft unter 60 m")
	assert_gt(_state().felled, felled, "Bäume gefällt")
	_run(_intent(Vector2.ZERO, 1.0), 90.0)
	assert_almost_eq(vm.height_agl(), 800.0, 0.5, "Gipfelhöhe 800 m")
	assert_false(world.use_tool(), "zu hoch für die Hängesäge")
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	await get_tree().process_frame
	assert_string_contains(hud.vehicle_readout(), "800", "Höhenanzeige")
	# Autopilot im Menü: steht in der Luft.
	world.input_enabled = false
	var p: Vector3 = world.rig.motion.pos
	for _i: int in 20:
		await get_tree().process_frame
	assert_lt(world.rig.motion.pos.distance_to(p), 2.0, "Autopilot hält die Lage")
	world.input_enabled = true
	_run(_intent(Vector2.ZERO, -1.0), 120.0)
	assert_true(vm.is_landed(), "gelandet")
	assert_true(world.fleet.exit_vehicle())


func test_plane_takes_off_and_bail_out_with_parachute() -> void:
	_give(["small_plane"])
	assert_true(world.fleet.board("small_plane"))
	var vm: VehicleMotion = world.rig.vehicle
	assert_true(vm.airborne, "Startautomatik")
	_run(_intent(Vector2(0.0, 1.0), 1.0), 30.0)
	assert_gt(vm.height_agl(), VehicleMotion.WING_MIN_AGL)
	assert_gt(Vector2(vm.pos.x, vm.pos.z).length(), FleetView.LANDING_RANGE + 100.0, "weit weg")
	# Drohnen-Abwurfbehälter (p6_click): Zielpunkt schräg voraus im Wald.
	assert_false(world.use_tool(), "ohne p6_click kein Abwurf")
	_state().upgrades["p6_click"] = true
	# Kompakte Welt (M5.5b Teil 3): nach 30 s Flug ist das Flugzeug über dem Bergkranz; zurück
	# über den Wald des Konzessionsgebiets.
	var edge: PackedFloat64Array = world.far_position()
	var back: Vector2 = Vector2(edge[0], edge[1]) * 0.97
	vm.pos = Vector3(back.x, world.renderer.ground_y(Vector3(back.x, 0.0, back.y)) + 120.0, back.y)
	world.rig.set_look(atan2(back.x, back.y), 0.0)
	_run(_intent(Vector2(0.0, 1.0), 1.0), 0.1)
	world.rig.set_look(world.rig.yaw, deg_to_rad(-45.0))
	world.fleet.update_marker()
	assert_eq(world.fleet.marker.shown.shape, VehicleAim.Shape.RING, "Zielmarke des Abwurfs")
	assert_true(world.fleet.marker.shown.in_range, "in Reichweite")
	var felled: float = _state().felled
	assert_true(world.use_tool(), "Abwurf trifft den Wald voraus")
	assert_gt(_state().felled, felled)
	assert_true(world.fleet.exit_vehicle(), "E: Absprung")
	assert_false(world.rig.in_vehicle())
	assert_true(world.rig.motion.parachute, "am Fallschirm")
	assert_eq(world.fleet.control_mode(), "parachute")
	var slot: PackedFloat64Array = _parked("small_plane")
	var air: PackedFloat64Array = world.fleet_view.nearest_airfield(slot[0], slot[1])
	assert_almost_eq(air[3], 0.0, 0.01, "Flugzeug fliegt allein zum Flugfeld zurück")
	assert_false(world.fleet.fast_travel("base"), "keine Dienstreise in der Luft")
	var t: float = 0.0
	while not world.rig.motion.on_ground and t < 120.0:
		world.rig.move(_intent(), DT)
		t += DT
	assert_true(world.rig.motion.on_ground, "gelandet nach %.0f s" % t)
	assert_false(world.rig.motion.parachute)


func test_request_fast_travel_and_field_office() -> void:
	_give(["pickup", "small_plane"])
	world.teleport(300.0, 40.0, 0.0)
	assert_true(world.fleet.request_vehicle("pickup", true), "Pick-up angefordert")
	var p: PackedFloat64Array = _parked("pickup")
	var pw: PackedFloat64Array = world.player_world()
	assert_lt(Vector2(p[0] - pw[0], p[1] - pw[1]).length(), 20.0, "vor dem Spieler geliefert")
	assert_true(world.fleet.request_vehicle("small_plane"), "Flügler: Reise zum Flugfeld")
	pw = world.player_world()
	assert_lt(world.fleet_view.nearest_airfield(pw[0], pw[1])[3], 30.0, "steht am Flugfeld")
	assert_false(world.fleet.has_office(), "anfangs kein Feldbüro")
	assert_false(world.fleet.fast_travel("office"))
	_state().felled = 2.0e6
	GameManager.flush_events()
	world.sync(true)
	assert_true(world.fleet.has_office(), "Feldbüro an der Front")
	assert_gt(_state().field_office_rho, 0.0)
	var office: Vector2 = world.fleet_view.office_position()
	assert_lt(office.length(), world.renderer.clear_radius, "auf gerodeter Fläche")
	assert_true(world.fleet.fast_travel("office"))
	pw = world.player_world()
	assert_lt(Vector2(pw[0], pw[1]).distance_to(office), 20.0, "Dienstreise ans Feldbüro")
	assert_true(world.fleet.fast_travel("base"))
	pw = world.player_world()
	assert_lt(Vector2(pw[0], pw[1]).length(), 8.0, "zurück am Landepad (Start-Lichtung)")
	var rho: float = _state().field_office_rho
	_state().felled = 2.6e6
	GameManager.flush_events()
	world.sync(true)
	assert_eq(_state().field_office_rho, rho, "kleines Wachstum: Büro bleibt (Hysterese)")


func test_bulldozer_blade_fells_on_contact() -> void:
	_give(["bulldozer"])
	_state().upgrades["p3_click"] = true
	var f: PackedFloat64Array = world.front_position()
	GameManager.submit(GameCommand.place("bulldozer", f[0], f[1], f[2]))
	world.sync(true)
	assert_true(world.fleet.board("bulldozer"))
	var felled: float = _state().felled
	for _i: int in roundi(8.0 / DT):
		world.rig.move(_intent(Vector2(0.0, 1.0)), DT)
		world.fleet._process(DT)
	assert_gt(_state().felled, felled, "das Schild fällt, was es berührt")


func test_save_in_vehicle_reloads_inside() -> void:
	_state().felled = 2.0e5
	_give(["pickup"])
	assert_true(world.fleet.board("pickup"))
	_run(_intent(Vector2(0.0, 1.0)), 2.0)
	world.sync(true)
	var st: GameState = _state()
	var inst: VehicleInstance = Fleet.instance_of(st, st.host_player, "pickup")
	assert_eq(st.host().vehicle, inst.id, "sitzt in seiner Instanz")
	var copy: GameState = (
		SaveCodec.deserialize(SaveCodec.serialize(st, 1.0e9), GameManager.defs).state
	)
	assert_eq(copy.host().vehicle, inst.id)
	GameManager.start_with_state(copy, false)
	await get_tree().process_frame
	assert_true(world.rig.in_vehicle(), "nach dem Laden wieder im Pick-up")
	assert_eq(world.rig.vehicle_id, "pickup")
	var pw: PackedFloat64Array = world.player_world()
	assert_almost_eq(pw[0], copy.host().x, 0.5)


## Fabrik-Umbau Paket C: Ein gekauftes Fahrzeug stellt der Spieler selbst ab (Ghost grün/rot,
## Linksklick setzt, Esc = Heimatplatz); Flügler bleiben an der Piste; Debug-Gaben starten
## den Platzier-Modus nicht.
func test_bought_vehicle_is_placed_by_the_player() -> void:
	var placer: VehiclePlacer = world.fleet.placer
	assert_not_null(placer)
	_state().felled = 2.0e5
	_give(["pickup"])
	placer._process(0.0)
	assert_eq(placer.active_id, "", "Debug-Gabe ist kein Kauf")
	var home: PackedFloat64Array = _parked("pickup")
	placer.announce("pickup")
	assert_true(placer.pending.has("pickup"))
	placer._process(0.0)
	assert_eq(placer.active_id, "pickup", "Platzier-Modus startet nach dem Kauf")
	placer._process(0.0)
	assert_true(placer.is_placing())
	# Rot auf dem eigenen Heimatplatz (das geparkte Fahrzeug ist eine Wand): nichts wird abgestellt.
	await get_tree().process_frame
	placer.aim_override = Vector2(home[0], home[1])
	placer.update_now()
	assert_eq(placer.last_verdict, VehiclePlaceCheck.Verdict.BLOCKED)
	assert_false(placer.confirm())
	assert_eq(_parked("pickup"), home, "Instanz bleibt am Heimatplatz")
	# Grün auf freier Fläche: Linksklick setzt, R dreht.
	var free_at: Vector2 = Vector2(2.0, -9.0)
	placer.aim_override = free_at
	placer.rotate_by(VehiclePlacer.ROTATE_STEP)
	placer.update_now()
	assert_eq(placer.last_verdict, VehiclePlaceCheck.Verdict.OK)
	var yaw: float = placer.yaw
	assert_true(placer.confirm())
	var at: PackedFloat64Array = _parked("pickup")
	assert_almost_eq(at[0], float(free_at.x), 0.01)
	assert_almost_eq(at[1], float(free_at.y), 0.01)
	assert_almost_eq(at[2], yaw, 0.001)
	assert_eq(placer.active_id, "")
	assert_null(placer.ghost)


func test_escape_keeps_home_spot_and_wing_stays_on_the_strip() -> void:
	var placer: VehiclePlacer = world.fleet.placer
	_give(["pickup", "small_plane"])
	var home: PackedFloat64Array = _parked("pickup")
	placer.announce("small_plane")
	assert_false(placer.pending.has("small_plane"), "Flügler stehen automatisch an der Piste")
	placer.announce("pickup")
	placer._process(0.0)
	assert_eq(placer.active_id, "pickup")
	placer.cancel()
	assert_eq(placer.active_id, "")
	assert_eq(_parked("pickup"), home, "Esc: Heimatplatz")
	assert_false(placer.pending.has("pickup"))

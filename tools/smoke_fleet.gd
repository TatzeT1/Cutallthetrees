class_name SmokeFleet
extends RefCounted
## Smoke-Test-Schritt „Fuhrpark“ (M5.5 Teil 3), ausgelagert aus tools/smoke_test.gd (gdlint:
## höchstens 1.000 Zeilen je Datei). Nutzt die Prüf- und Eingabe-Hilfen des Smoke-Tests.

var smoke: Node
var main: Node
var world: GameWorld


func _init(p_smoke: Node) -> void:
	smoke = p_smoke
	main = smoke.get("_main") as Node
	world = smoke.get("_world") as GameWorld


func _c(cond: bool, what: String) -> bool:
	return smoke.call("_check", cond, what) as bool


func _done(text: String) -> void:
	smoke.call("_ok", text)


## Fuhrpark (M5.5 Teil 3, Abnahme; seit M5.8 Kauf beim Händler, Befehl `shop_buy`),
## Ein-/Aussteigen per E, Fahren, Fahrzeug-Rad und Dienstreise per Taste, Motorton; Flug auf
## Gipfelhöhe – Fallschirm – zu Fuß – Baum fällen.
func run() -> void:
	GameManager.start_new(false)
	await smoke.get_tree().process_frame
	var st: GameState = GameManager.session.state
	var rig: PlayerRig = world.rig
	st.felled = 2.0e5
	st.bought["p1"] = 20
	st.bought["p2"] = 1
	st.capital = 1000.0
	world.sync(true)
	# M5.8 (`docs/FORTSCHRITT.md` 5): Fahrzeuge stehen beim Händler, nicht mehr im Skilltree.
	var offer: ShopCatalog.Offer = null
	for o: ShopCatalog.Offer in ShopCatalog.offers(GameManager.session.defs, st, st.host()):
		if o.id == "pickup":
			offer = o
	_c(offer != null and offer.affordable, "Händler: Pick-up kaufbar")
	ShopAccess.to_counter(GameManager.session.defs, st.host())
	GameManager.submit(GameCommand.shop_buy("pickup"))
	world.sync(true)
	await smoke.get_tree().process_frame
	_c(Fleet.owns(st, "pickup"), "Pick-up beim Händler gekauft")
	# Neben den Pick-up treten und mit E einsteigen.
	var node: Node3D = world.fleet_view.node_of("pickup")
	if not _c(node != null, "Pick-up steht am Basislager"):
		return
	rig.place(node.position + Vector3(3.6, 0.0, 0.0), rig.yaw)
	await smoke.get_tree().process_frame
	smoke.call("_press_action", "interact")
	await smoke.get_tree().process_frame
	_c(rig.in_vehicle() and rig.vehicle_id == "pickup", "E: eingestiegen")
	var p0: Vector3 = rig.motion.pos
	Input.action_press("move_forward")
	for _i: int in 2000:
		await smoke.get_tree().process_frame
		if rig.motion.pos.distance_to(p0) > 4.0:
			break
	Input.action_release("move_forward")
	var driven: float = rig.motion.pos.distance_to(p0)
	_c(driven > 2.0, "W: gefahren (%.1f m)" % driven)
	_c(AudioManager.engine_kind() == "motor", "Motorton am eigenen Fahrzeug")
	var engine: AudioStreamPlayer = AudioManager.get_node("Engine") as AudioStreamPlayer
	_c(engine.playing and engine.volume_db > -30.0, "Motor hörbar (%.0f dB)" % engine.volume_db)
	# Playtest-Runde 2, Paket A: Verfolgerkamera hinter dem Pick-up, Fahrer sitzt; V wechselt
	# ins Cockpit und zurück, H hupt.
	var back: Vector3 = rig.camera().global_position - rig.vehicle.pos
	_c(
		rig.chase_on and rig.driven != null and back.dot(-rig.vehicle.forward()) > 3.0,
		"Verfolgerkamera hinter dem Fahrzeug"
	)
	_c(rig.driven != null and rig.driven.figures.size() == 1, "Spielfigur am Fahrersitz")
	smoke.call("_press_action", "toggle_view")
	await smoke.get_tree().process_frame
	_c(not rig.chase_on and rig.cockpit_name() != "", "V: Cockpit")
	smoke.call("_press_action", "toggle_view")
	await smoke.get_tree().process_frame
	_c(rig.chase_on, "V: zurück zur Verfolgerkamera")
	var horns: int = AudioManager.played_count(AudioCues.HORN)
	smoke.call("_press_action", "horn")
	await smoke.get_tree().process_frame
	_c(AudioManager.played_count(AudioCues.HORN) > horns, "H: Hupe")
	Input.action_press("jump")
	for _i: int in 2000:
		await smoke.get_tree().process_frame
		if rig.vehicle == null or absf(rig.vehicle.speed) < 0.5:
			break
	Input.action_release("jump")
	smoke.call("_press_action", "interact")
	await smoke.get_tree().process_frame
	_c(not rig.in_vehicle(), "E: ausgestiegen")
	# Fahrzeug-Rad (R halten) und Dienstreise (T).
	var wheel: VehicleWheel = main.get("vehicle_wheel") as VehicleWheel
	var down: InputEventAction = InputEventAction.new()
	down.action = "vehicle_wheel"
	down.pressed = true
	smoke.get_viewport().push_input(down)
	await smoke.get_tree().process_frame
	_c(wheel.is_open() and not world.input_enabled, "R: Fahrzeug-Rad offen, Welt ruht")
	_c(wheel.vehicle_ids().has("pickup"), "Rad zeigt den Pick-up")
	wheel.choose("pickup")
	await smoke.get_tree().process_frame
	_c(not wheel.is_open() and world.input_enabled, "Rad geschlossen")
	var travel: FastTravelMenu = main.get("travel_menu") as FastTravelMenu
	world.teleport(250.0, 30.0, 0.0)
	smoke.call("_press_action", "fast_travel")
	await smoke.get_tree().process_frame
	_c(travel.visible, "T: Dienstreise offen")
	travel.choose("base", true)
	await smoke.get_tree().process_frame
	var base: PackedFloat64Array = world.player_world()
	_c(Vector2(base[0], base[1]).length() < 1.0, "Dienstreise zum Basislager")
	# Hubschrauber: auf Gipfelhöhe steigen und landen.
	GameManager.submit(GameCommand.debug("give_vehicle", 0.0, "helicopter"))
	world.sync(true)
	world.fleet.board("helicopter")
	Input.action_press("jump")
	for _i: int in 3000:
		await smoke.get_tree().process_frame
		if rig.vehicle == null or rig.vehicle.height_agl() > 6.0:
			break
	Input.action_release("jump")
	_c(rig.vehicle != null and rig.vehicle.height_agl() > 5.0, "Hubschrauber steigt")
	_c(AudioManager.engine_kind() == "heli", "Rotor-Ton")
	world.fleet.leave_vehicle()
	# Kleinflugzeug: Start, Gipfelhöhe, Absprung, zu Fuß landen, Baum fällen.
	GameManager.submit(GameCommand.debug("give_vehicle", 0.0, "small_plane"))
	world.sync(true)
	_c(world.fleet.board("small_plane"), "ins Kleinflugzeug gestiegen")
	var vm: VehicleMotion = rig.vehicle
	var border: WorldBorder = rig.border
	rig.border = null  # Weltgrenze bremst den Geradeausflug, der Steigtest braucht freie Bahn
	var t: float = 0.0
	var climb: PlayerMotion.Intent = PlayerMotion.Intent.new()
	climb.move = Vector2(0.0, 1.0)
	climb.vertical = 1.0
	while vm.height_agl() < vm.def.ceiling - 1.0 and t < 600.0:
		rig.move(climb, 0.1)
		t += 0.1
	_c(
		vm.height_agl() >= vm.def.ceiling - 1.0,
		"Gipfelhöhe %.0f m nach %.0f s" % [vm.height_agl(), t]
	)
	rig.border = border
	_c(AudioManager.engine_kind() != "", "Propeller-Ton")
	await smoke.get_tree().process_frame
	_c(world.fleet.exit_vehicle() and rig.motion.parachute, "Absprung am Fallschirm")
	var fall: float = 0.0
	while not rig.motion.on_ground and fall < 300.0:
		rig.move(PlayerMotion.Intent.new(), 0.1)
		fall += 0.1
	_c(rig.motion.on_ground and not rig.motion.parachute, "gelandet nach %.0f s" % fall)
	world.sync(true)
	world.renderer.flush()
	var near: ForestCells.TreeInfo = smoke.call("_nearest_standing") as ForestCells.TreeInfo
	var felled_ok: bool = false
	if near == null:
		world.debug_action("teleport_front")
		near = smoke.call("_nearest_standing") as ForestCells.TreeInfo
	if _c(near != null, "nach der Landung Wald in der Nähe"):
		world.step_to(near, 1.6)
		var before: float = st.felled
		for _i: int in 10:
			world.use_tool()
		felled_ok = st.felled > before
	_c(felled_ok, "zu Fuß einen Baum gefällt")
	_done(
		(
			(
				"Fuhrpark: Pick-up gekauft und %.1f m gefahren, Rad, Dienstreise, Heli, "
				+ "Kleinflugzeug auf %.0f m, Fallschirm %.0f s, Baum gefällt"
			)
			% [driven, vm.def.ceiling, fall]
		)
	)

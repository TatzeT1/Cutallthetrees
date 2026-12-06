extends GutTest
## Szenen-Host und Basis (Basis-Umbau B7): Start am Ort des Spielers, Warp Basis -> Welt -> Basis
## über den Befehl `travel`, Welt parkt in der Basis, abgelehnte Reisen, Haltetaste H.

const MAIN: PackedScene = preload("res://scenes/main.tscn")

var main: Node
var world: GameWorld
var host: SceneHost


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)
	main = MAIN.instantiate()
	main.set("start_in_base", true)
	add_child(main)
	world = main.get_node("World") as GameWorld
	host = main.get("scene_host") as SceneHost
	await get_tree().process_frame


func after_each() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()


func _me() -> PlayerState:
	return GameManager.session.state.host()


## Lässt den Host Bilder mit festem Zeitschritt laufen, bis kein Warp mehr läuft.
func _finish_warp() -> void:
	var guard: int = 0
	while host.busy() and guard < 600:
		host.advance(1.0 / 30.0)
		guard += 1
	assert_false(host.busy(), "Warp endet")


func test_start_in_base_parks_world() -> void:
	assert_true(host.enabled)
	assert_true(host.in_base())
	assert_true(world.parked)
	assert_false(world.visible)
	assert_not_null(host.base)
	assert_true(_me().in_base())
	assert_eq(get_viewport().get_camera_3d(), host.base.rig.camera(), "Basis-Kamera aktiv")
	assert_null(world.environment.environment, "Welt-Umgebung ruht")


func test_without_flag_stays_in_world() -> void:
	main.queue_free()
	await get_tree().process_frame
	GameManager.stop()
	GameManager.start_new(false)
	main = MAIN.instantiate()
	add_child(main)
	world = main.get_node("World") as GameWorld
	host = main.get("scene_host") as SceneHost
	await get_tree().process_frame
	assert_false(host.enabled)
	assert_false(world.parked)
	assert_true(world.visible)
	assert_eq(get_viewport().get_camera_3d(), world.rig.camera())


func test_warp_to_world_and_back() -> void:
	assert_eq(host.go_world(), "")
	assert_true(host.busy())
	assert_false(world.input_enabled, "Eingabe gesperrt während des Warps")
	_finish_warp()
	assert_false(host.in_base())
	assert_false(world.parked)
	assert_true(world.visible)
	assert_not_null(world.environment.environment)
	assert_null(host.base, "Basis freigegeben")
	assert_true(_me().loc.begins_with("world:"))
	assert_eq(get_viewport().get_camera_3d(), world.rig.camera())
	assert_true(world.input_enabled, "Eingabe nach dem Warp frei")
	assert_gte(host.last_warp_s * 1.0, 0.0)
	assert_eq(host.go_home(), "")
	_finish_warp()
	assert_true(host.in_base())
	assert_true(world.parked)
	assert_true(_me().in_base())
	assert_not_null(host.base)


func test_warp_phases_take_at_least_min_duration() -> void:
	host.go_world()
	var t: float = 0.0
	while host.busy() and t < 20.0:
		host.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	assert_gte(t, SceneHost.WARP_MIN_S - 0.05)
	assert_lt(t, 4.0, "Wechsel höchstens 4 s")


func test_carrying_logs_refuses_travel() -> void:
	var me: PlayerState = _me()
	# Stämme auf der Trage gehen in den Schacht (B3); auf der Pritsche bleibt die Reise gesperrt.
	me.truck_logs = PackedInt32Array([1])
	var reasons: Array[String] = []
	host.refused.connect(func(r: String) -> void: reasons.append(r))
	assert_eq(host.go_world(), TravelCommand.CARRYING)
	assert_false(host.busy())
	assert_true(host.in_base(), "bleibt in der Basis")
	assert_eq(reasons, [TravelCommand.CARRYING])


func test_busy_blocks_second_travel() -> void:
	host.go_world()
	assert_eq(host.go_home(), "busy")
	_finish_warp()


func test_pad_triggers_warp() -> void:
	var rig: PlayerRig = host.base.rig
	rig.place(Vector3(host.base.pad_pos.x, 0.0, host.base.pad_pos.y), 0.0)
	host.base.input_enabled = true
	# Das Feld löst erst nach der Wartezeit aus; vorher steht der Spieler nur darauf.
	host.base._pad_armed = true
	host.base._process(BaseWorld.PAD_DWELL_S * 0.5)
	assert_false(host.busy())
	host.base._process(BaseWorld.PAD_DWELL_S)
	assert_true(host.busy())
	_finish_warp()
	assert_false(host.in_base())


func test_arrival_in_base_is_off_the_pad() -> void:
	host.go_world()
	_finish_warp()
	host.go_home()
	_finish_warp()
	assert_false(host.base.on_pad(), "Ankunft nicht auf dem Feld (kein Dauer-Warp)")
	host.base._process(2.0)
	assert_false(host.busy())


func test_world_keeps_simulating_while_in_base() -> void:
	var tick0: int = GameManager.session.state.sim_tick
	GameManager.session.advance(5.0)
	GameManager.ticked.emit()
	assert_gt(GameManager.session.state.sim_tick, tick0)
	assert_true(world.parked)


func test_body_reported_in_base_coordinates() -> void:
	host.base.rig.place(Vector3(3.0, 0.0, 2.0), 0.5)
	host.base.report_body()
	assert_almost_eq(_me().x, 3.0, 0.01)
	assert_almost_eq(_me().z, 2.0, 0.01)
	assert_eq(_me().loc, PlayerState.LOC_BASE)


func test_home_hold_needs_one_second() -> void:
	var h: HomeHold = HomeHold.new()
	assert_false(h.step(true, 0.6))
	assert_false(h.step(false, 0.1), "Loslassen setzt zurück")
	assert_false(h.step(true, 0.6))
	assert_true(h.step(true, 0.5))
	assert_false(h.step(true, 0.5), "feuert nur einmal je Halten")
	assert_almost_eq(h.progress(), 1.0, 0.001)
	h.step(false, 0.0)
	assert_eq(h.progress(), 0.0)


func test_home_key_held_in_world_returns_home() -> void:
	host.go_world()
	_finish_warp()
	host.advance(0.1)  # ein Leerlauf-Bild ohne Taste
	Input.action_press(SceneHost.ACTION_HOME)
	for i: int in 20:
		host.advance(0.1)
	Input.action_release(SceneHost.ACTION_HOME)
	assert_true(host.busy() or host.in_base(), "H 1 s gehalten löst die Heimkehr aus")
	_finish_warp()
	assert_true(host.in_base())


func test_home_key_tapped_does_nothing() -> void:
	host.go_world()
	_finish_warp()
	Input.action_press(SceneHost.ACTION_HOME)
	for i: int in 4:
		host.advance(0.1)
	Input.action_release(SceneHost.ACTION_HOME)
	host.advance(0.1)
	assert_false(host.busy())
	assert_false(host.in_base())


func test_disable_returns_to_world() -> void:
	host.disable()
	assert_false(host.enabled)
	assert_false(world.parked)
	assert_null(host.base)
	assert_eq(get_viewport().get_camera_3d(), world.rig.camera())


func test_warp_plays_cues_and_reveals() -> void:
	var fx: TravelFx = main.get("travel_fx") as TravelFx
	host.go_world()
	var max_reveal: float = 0.0
	var guard: int = 0
	while host.busy() and guard < 600:
		host.advance(1.0 / 30.0)
		max_reveal = maxf(max_reveal, fx.reveal)
		guard += 1
	assert_gt(max_reveal, 0.9, "Szene baut sich auf")
	assert_false(fx.visible, "Overlay danach aus")
	assert_true(AudioCues.has_cue(AudioCues.WARP_OUT))
	assert_true(AudioCues.has_cue(AudioCues.WARP_IN))


func test_slow_frames_keep_tunnel_closed() -> void:
	host.go_world()
	for _i: int in 40:
		host.advance(1.0 / 30.0)
		if host.warp_progress() > 0.8:
			break
	# Langsame Bilder (0,2 s) nach dem Tausch: Tunnel bleibt zu, bis es ruhig wird.
	for _i: int in 6:
		host.advance(0.2)
	assert_true(host.busy(), "Tunnel läuft weiter")
	_finish_warp()


func test_prewarm_runs_once_and_ends_in_base() -> void:
	SceneHost.prewarmed = false
	assert_true(host.begin_prewarm())
	assert_false(host.begin_prewarm(), "nur einmal")
	_finish_warp()
	assert_true(host.in_base())
	assert_true(world.parked)
	assert_eq(get_viewport().get_camera_3d(), host.base.rig.camera())


## Spawn-Fehler (exe 65cac86a): Neue Spieler haben x = z = 0 = Hallenecke; sie standen vor der Wand.
func _enter_with(x: float, z: float) -> Vector2:
	var me: PlayerState = _me()
	me.x = x
	me.z = z
	me.yaw = 1.0
	host.base.enter(me, false)
	var p: Vector3 = host.base.rig.motion.pos
	return Vector2(p.x, p.z)


func _in_hall_a(p: Vector2) -> bool:
	# Eingangsflur: x 68..86, z 4..24 (Basis-Meter).
	return p.x > 69.0 and p.x < 85.0 and p.y > 5.0 and p.y < 23.0


func test_new_game_spawns_inside_hall() -> void:
	assert_true(_in_hall_a(Vector2(host.base.rig.motion.pos.x, host.base.rig.motion.pos.z)))
	assert_true(_in_hall_a(_enter_with(0.0, 0.0)), "Ursprung 0/0 -> Ankunftsplatz")
	assert_almost_eq(_enter_with(0.0, 0.0).x, host.base.arrival_pos().x, 0.01)


func test_old_save_outside_position_falls_back_to_spawn() -> void:
	for p: Vector2 in [
		Vector2(900.0, 700.0),
		Vector2(-3.0, 4.0),
		Vector2(60.0, -5.0),
		Vector2(0.2, -0.2),
		Vector2(INF, 0.0),
	]:
		var got: Vector2 = _enter_with(p.x, p.y)
		assert_true(_in_hall_a(got), "Lage %s -> in der Halle" % str(p))
		assert_almost_eq(got.x, host.base.arrival_pos().x, 0.01)


func test_valid_saved_position_is_kept() -> void:
	var got: Vector2 = _enter_with(82.0, 12.0)
	assert_almost_eq(got.x, 82.0, 0.01)
	assert_almost_eq(got.y, 12.0, 0.01)

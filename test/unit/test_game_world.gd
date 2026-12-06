extends GutTest
## Hauptszene mit freier Ego-Welt (M5.5 Teil 1): Fällen nur in Reichweite (genau der
## anvisierte Baum fällt, die Front nicht), Halten = Dauerschlag, Streaming um die Kamera,
## gleitender Ursprung bis 1.000 km, Freiflug-Höhen mit Sicht, Himmel und Maßstab,
## Umweltprüfer in der Welt, Ereignis-Karten, Dialoge sperren Welt und Maus, Spielstand
## mit Spielerposition. Läuft headless auf einem neuen Spiel ohne Speichern.

const MAIN: PackedScene = preload("res://scenes/main.tscn")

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


func _cam() -> Camera3D:
	return world.rig.camera()


func _streamer() -> ForestStreamer:
	return world.renderer.streamer


## Nächster stehender Baum zu den Füßen.
func _nearest() -> ForestCells.TreeInfo:
	var list: Array[ForestCells.TreeInfo] = _streamer().standing_near(world.rig.motion.pos, 40.0, 1)
	return list[0] if not list.is_empty() else null


## Nächster stehender Baum, der mindestens ein halber mittlerer Baum ist (Baumklassen,
## M5.5b Teil 3: Jungbäume fallen mit einem Hieb).
func _nearest_heavy() -> ForestCells.TreeInfo:
	var k: Concession = GameManager.session.concession()
	for t: ForestCells.TreeInfo in _streamer().standing_near(world.rig.motion.pos, 40.0, 64):
		if k.weight(t.cls) >= 0.5:
			return t
	return null


## Vor einen schweren Baum treten und ihn anvisieren; gibt das tatsächliche Ziel zurück.
func _approach_heavy() -> ForestCells.TreeInfo:
	var t: ForestCells.TreeInfo = _nearest_heavy()
	assert_not_null(t, "ein Kronenbaum in der Nähe")
	world.step_to(t, 1.6)
	return world.target_tree()


## Vor den nächsten Baum treten und ihn anvisieren; gibt das tatsächliche Ziel zurück.
func _approach() -> ForestCells.TreeInfo:
	var t: ForestCells.TreeInfo = _nearest()
	assert_not_null(t, "ein Baum in der Nähe")
	world.step_to(t, 1.6)
	return world.target_tree()


func test_scene_builds_free_world() -> void:
	assert_true(world.rig is PlayerRig)
	assert_true(_cam().current)
	assert_almost_eq(_cam().global_position.y, ViewEnvelope.EYE_HEIGHT, 1e-4, "Augenhöhe")
	assert_gt(_streamer().loaded_chunks(), 50, "Chunks um die Kamera geladen")
	assert_gt(world.renderer.standing_count(), 20000, "Wald in Lebensgröße")
	assert_true(world.input_enabled, "Welt nimmt Eingaben an")
	assert_false((main.get_node("UI/SkillTree") as SkillTreeView).is_open, "Baum geschlossen")
	assert_true(main.call("wants_captured_mouse") as bool, "Maus gefangen")
	assert_eq(world.origin.x, 0.0)


func test_last_strike_fells_exactly_the_target() -> void:
	# Ein Baum mit Gewicht w fällt nach ceil(w / Bäume je Schlag) Schlägen (Baumklassen, M5.5b
	# Teil 3). Seit M5.6b mit dem Brotmesser statt der Axt (der Zahnstocher bräuchte Hunderte).
	GameManager.session.state.tool_level = 3
	world.sync()
	var tpc: float = GameManager.session.eco.click_trees(GameManager.session.state)
	var t: ForestCells.TreeInfo = _approach_heavy()
	assert_not_null(t, "Baum im Fadenkreuz in Reichweite")
	assert_true(world.has_target())
	var st: GameState = GameManager.session.state
	var n: int = ceili(1.0 / GameManager.session.strike_share(t) - 1e-9)
	assert_gt(n, 2, "mehrere Hiebe")
	var center: Vector3 = _streamer().local_of(t)
	var standing_before: int = _streamer().standing_near(center, 25.0, 9999).size()
	var stumps_before: int = _streamer().visible_stumps()
	var cap0: float = st.capital
	watch_signals(world)
	for i: int in n - 1:
		assert_true(world.use_tool(), "Schlag %d trifft" % (i + 1))
		assert_true(_streamer().is_standing(t), "nach %d Schlägen steht er" % (i + 1))
	assert_true(world.use_tool())
	assert_false(_streamer().is_standing(t), "genau der anvisierte Baum fiel")
	assert_almost_eq(st.felled, n * tpc, 1e-6, "n Schläge × Bäume je Schlag")
	assert_eq(st.clicks, n)
	assert_almost_eq(world.renderer.felled_trees, 0.0, 1e-6, "an der Front fiel keiner")
	assert_eq(
		_streamer().standing_near(center, 25.0, 9999).size(),
		standing_before - 1,
		"ein Baum fehlt im Umkreis"
	)
	assert_eq(_streamer().visible_stumps(), stumps_before + 1, "Stumpf bleibt")
	assert_gte(world.effects.falling_count(), 1, "kippt sichtbar um")
	assert_signal_emit_count(world, "click_feedback", n)
	assert_signal_emit_count(world, "wood_felled", 1)
	# Handholz (M5.7 Teil 2, M5.8 B2): Geld erst beim Abholer bzw. Händler; der Stamm kommt in
	# einen Hand-Polter am Stumpf. Er bleibt ohne Taste liegen; den Polter angeschaut, nimmt E ihn.
	assert_eq(st.capital, cap0, "Fällen allein zahlt nichts")
	assert_eq(st.progress.piles.hand_count() + st.host().logs.size(), 1, "ein Stamm entstanden")
	world.sync()
	assert_eq(st.host().logs.size(), 0, "ohne Taste nicht aufgenommen (Einstellung aus)")
	var pw: PackedFloat64Array = world.player_world()
	var pile: int = LogCommands.nearest_pile(st.progress.piles, Vector2(pw[0], pw[1]), 8.0)
	var at: Vector2 = LogCommands.pile_pos(st.progress.piles, pile)
	assert_true(at.is_finite(), "Polter am Stumpf")
	var aim: Vector3 = world.interact.log_point(at) - world.rig.camera().global_position
	world.rig.set_look(atan2(-aim.x, -aim.z), atan2(aim.y, Vector2(aim.x, aim.z).length()))
	world.interact.probe()
	assert_eq(world.interact.prompt.action, Interaction.Action.PICKUP, "Hinweis „E – Aufheben“")
	Input.action_press("interact")
	assert_true(world.interact.press(), "E hebt auf")
	assert_true(world.interact.is_holding(), "E gehalten")
	world.interact.call("_process_hold", Interaction.HOLD_DELAY_S - 0.02)
	assert_true(world.interact.is_holding(), "vor der Verzögerung kein Wiederholschritt")
	world.interact.call("_process_hold", 0.04)
	assert_false(world.interact.is_holding(), "nach HOLD_DELAY_S Schritt: nichts mehr da, Ende")
	Input.action_release("interact")
	world.interact.release()
	assert_eq(st.host().logs.size(), 1, "mit E aufgenommen")
	assert_eq(world.interact.handover.incoming(), 1, "fliegt zur Trage")
	await wait_seconds(SaleHandoverView.PICKUP_S + 0.1)
	assert_true(world.rig.carry_view.carrier_shown(), "Trage sichtbar")


## Bleibt das Loslassen-Ereignis von E aus, endet das Halten trotzdem (Tastenzustand je Bild).
func test_holding_e_ends_without_release_event() -> void:
	world.interact.set("_holding", true)
	Input.action_release("interact")
	world.interact.call("_process_hold", 0.5)
	assert_false(world.interact.is_holding(), "E nicht mehr gedrückt: Halten endet")


## Die Sichtschneise der Verfolgerkamera ist global: Ein neues Rig löscht einen veralteten Wert,
## ein Rig, das den Baum verlässt (Titel, Laden), räumt seinen eigenen ab.
func test_chase_cut_does_not_outlive_the_rig() -> void:
	var stale: Vector4 = Vector4(5.0, 0.0, 5.0, 12.0)
	RenderingServer.global_shader_parameter_set("chase_eye", stale)
	PlayerRig.chase_eye_written = stale
	var rig: PlayerRig = PlayerRig.new()
	add_child(rig)
	assert_eq(PlayerRig.chase_eye_written.w, 0.0, "neues Rig löscht die alte Schneise")
	rig.call("_set_chase_cut", Vector3.ONE, Vector3.ZERO, 10.0)
	assert_eq(PlayerRig.chase_eye_written.w, 10.0, "Schneise gesetzt")
	remove_child(rig)
	assert_eq(PlayerRig.chase_eye_written.w, 0.0, "beim Verlassen des Baums gelöscht")
	rig.free()
	world.rig.camera().make_current()


func test_strike_without_target_earns_nothing() -> void:
	world.rig.set_look(0.0, deg_to_rad(80.0))
	var st: GameState = GameManager.session.state
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	watch_signals(world)
	assert_false(world.has_target())
	assert_false(world.use_tool(), "Schlag in den Himmel")
	assert_eq(st.felled, 0.0)
	assert_eq(st.clicks, 0)
	assert_eq(st.capital, GameManager.defs.start_capital, "kein Ertrag ohne Ziel")
	assert_signal_emitted(world, "missed")
	assert_eq(hud.hint_key(), "HINT_NO_TARGET")
	assert_true(world.rig.is_tool_swinging(), "Schwung in die Luft")


func test_tree_out_of_reach_is_no_target() -> void:
	var t: ForestCells.TreeInfo = _nearest()
	world.step_to(t, GameWorld.REACH_AXE + 2.0)
	assert_false(world.has_target(), "5 m entfernt: außer Reichweite")
	assert_false(world.use_tool())
	world.step_to(t, 1.4)
	assert_true(world.has_target(), "hingehen hilft")


func test_holding_strikes_four_times_per_second() -> void:
	var t: ForestCells.TreeInfo = _approach()
	assert_not_null(t)
	world.set("_holding", true)
	for i: int in 4:
		world.call("_process_hold", 0.25)
	assert_eq(world.strikes, 4, "4 Schläge je Sekunde")
	world.set("_holding", false)
	world.call("_process_hold", 1.0)
	assert_eq(world.strikes, 4, "losgelassen: Ruhe")
	# R3-11: ein Ruckler holt höchstens zwei Schläge nach.
	world.set("_holding", true)
	world.call("_process_hold", 5.0)
	assert_lte(world.strikes, 7, "Ruckler: höchstens zwei Schläge")
	# Hand-Fällen: Das Minigame schluckt das Loslassen; danach darf nichts nachlaufen, und die
	# Axt schlägt nicht weiter in die Luft, bis neu gedrückt wird.
	world.set("_holding", true)
	world.rig.station_lock = true
	world.call("_process_hold", 0.1)
	world.rig.swing_tool()
	world.fell.call("_close")
	assert_false(world.rig.is_tool_swinging(), "Schlag endet sofort")
	var before: int = world.strikes
	world.call("_process_hold", 2.0)
	assert_eq(world.strikes, before, "kein Schlag ohne neue Eingabe")
	var held: bool = world.get("_holding")
	assert_false(held, "kein Halten nach dem Minigame")


## M5.5 Teil 4: Die Front fällt über die Fall-Welle (Fenster aus der Rate), der Aufprall ist
## geplant; Sprünge haben kein Fenster.
func test_front_fells_with_animation_but_jumps_do_not() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p5"] = 12
	# Der Wald beginnt erst hinter dem Betriebsgelände (rund 30 m): Front dorthin legen.
	st.felled = 165.0
	world.sync(true)
	var ft: FrontThrottle = world.get("_front_throttle") as FrontThrottle
	ft.enabled = false
	var s: ForestStreamer = _streamer()
	var rate: float = GameManager.session.eco.trees_per_second(st)
	for _i: int in 30:
		st.felled += rate * 0.1
		world.sync()
		world._process(0.1)
	assert_almost_eq(s.fall_window, rate * FallWave.DURATION_S, 1e-6, "Fenster aus der Rate")
	assert_lt(s.count_eff, s.felled_eff, "eben gefallene Bäume bleiben sichtbar, bis sie liegen")
	assert_eq(world.animals.alive_count(), 1, "das erste Fällen scheucht ein Tier auf")
	world._process(0.05)
	var waving: int = 0
	for n: Node in s.find_children("*Mid*", "MultiMeshInstance3D", true, false):
		var mat: ShaderMaterial = (n as MultiMeshInstance3D).material_override as ShaderMaterial
		if mat != null and (mat.get_shader_parameter("fall_param") as Vector4).y > 0.0:
			waving += 1
	assert_gt(waving, 0, "Shader-Werte der Welle gesetzt")
	st.felled = 300.0
	world.sync(true)
	assert_eq(s.fall_window, 0.0, "Sprung: keine Fall-Animation")
	assert_eq(s.count_eff, s.felled_eff)
	assert_eq(world.effects.falling_count(), 0)
	assert_eq(world.animals.alive_count(), 0)


func test_walking_streams_chunks() -> void:
	var before: Dictionary[Vector2i, bool] = _streamer().grid.loaded.duplicate()
	# Kompakte Welt (M5.5b Teil 3): 860 m weiter, noch im Konzessionsgebiet.
	world.teleport(700.0, 500.0, 0.0)
	assert_eq(_streamer().pending_chunks(), 0, "nach dem Teleport alles gebaut")
	var shared: int = 0
	for key: Vector2i in _streamer().grid.loaded:
		if before.has(key):
			shared += 1
	assert_eq(shared, 0, "860 m weiter: komplett neue Chunks")
	assert_gt(world.renderer.standing_count(), 15000, "keine Lücke im Wald")
	var pw: PackedFloat64Array = world.player_world()
	assert_almost_eq(pw[0], 700.0, 1.0, "Teleport (höchstens aus einem Stamm geschoben)")
	# Laufen: ein paar Bilder vorwärts lädt Chunks nach (höchstens 2 je Bild).
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	it.sprint = true
	world.rig.set_flying(true)
	var loaded0: int = _streamer().chunks_built
	for _i: int in 40:
		world.rig.move(it, 0.5)
		world.call("_apply_view")
		# Chunks werden auf Arbeits-Threads gebaut und erst im nächsten Bild übernommen.
		await get_tree().process_frame
	assert_gt(_streamer().chunks_built, loaded0, "beim Laufen nachgeladen")


func test_origin_rebases_without_moving_the_world() -> void:
	world.rig.set_flying(true)
	world.rig.place(Vector3(3200.0, 0.0, 40.0), 0.0)
	var wx: float = world.origin.world_x(world.rig.motion.pos)
	world.call("_maybe_rebase")
	assert_eq(world.origin.x, 4096.0, "Ursprung auf das Raster verlagert")
	assert_lt(absf(world.rig.motion.pos.x), WorldOrigin.CELL, "lokale Lage klein")
	assert_almost_eq(world.origin.world_x(world.rig.motion.pos), wx, 1e-3, "Welt bleibt")
	var gm: ShaderMaterial = world.renderer.ground_material()
	world.call("_apply_view")
	assert_eq(gm.get_shader_parameter("world_origin") as Vector2, Vector2(4096.0, 0.0))
	# Zurück in den Wald des Konzessionsgebiets, ohne den Ursprung zu verlagern.
	world.rig.place(world.origin.to_local(700.0, 0.0, 300.0), 0.0)
	world.call("_apply_view")
	world.renderer.flush()
	world.rig.set_flying(false)
	assert_eq(world.origin.x, 4096.0, "Ursprung bleibt verlagert")
	var t: ForestCells.TreeInfo = _approach()
	assert_not_null(t, "Picking nach der Verlagerung")


func test_far_from_origin_stays_precise() -> void:
	# Kompakte Welt (M5.5b Teil 3): „weit draußen“ ist der Rand des Konzessionsgebiets; der
	# gleitende Ursprung springt dort nicht (Verlagerung erst ab 3 km).
	var g: PackedFloat64Array = world.far_position()
	assert_between(Vector2(g[0], g[1]).length(), 800.0, 1300.0, "am Rand der Konzession")
	world.teleport(g[0], g[1], 0.0)
	assert_lt(Vector2(world.rig.motion.pos.x, world.rig.motion.pos.z).length(), WorldOrigin.CELL)
	var t: ForestCells.TreeInfo = _nearest()
	if t == null:
		pass_test("dort ist schon gerodet oder kein Wald")
		return
	world.step_to(t, 1.6)
	var target: ForestCells.TreeInfo = world.target_tree()
	assert_not_null(target, "Ziel in Reichweite auch bei 1.000 km")
	var base: Vector3 = _streamer().local_of(t)
	assert_almost_eq(
		Vector2(base.x - world.rig.motion.pos.x, base.z - world.rig.motion.pos.z).length(),
		1.6,
		0.01,
		"auf den Zentimeter"
	)


func test_heights_set_camera_fog_and_sky() -> void:
	# Klarer Mittag (ein neues Spiel beginnt mit Morgennebel, M5.13 Punkt 4).
	var sk: DefsSky.SkyDef = GameManager.defs.sky
	SkyCycle.set_phase(sk, GameManager.session.state.sky, SkyCycle.phase_at_solar(sk, 0.5))
	SkyCycle.force_mist(GameManager.session.state.sky, false)
	world._process(0.016)
	var top_day: Color = world.look.sky_colors()[0]
	world.debug_action("free_flight")
	assert_true(world.rig.is_flying())
	var prev_stage: float = -1.0
	for i: int in ViewEnvelope.knot_count():
		var h: float = ViewEnvelope.knot(i, 0)
		world.rig.set_height(h)
		world._process(0.016)
		var v: ViewEnvelope.View = ViewEnvelope.at(h)
		assert_almost_eq(_cam().global_position.y, h, h * 1e-4)
		assert_almost_eq(_cam().far, v.far, v.far * 1e-6)
		var expected_fog: float = world.look.fog_density_for(v.fog_density, v.space)
		assert_almost_eq(
			world.environment.environment.fog_density, expected_fog, expected_fog * 1e-4
		)
		assert_gte(world.renderer.ground_half_size(), _cam().far, "Boden bis zur Fernebene")
		var sun: DirectionalLight3D = world.get_node("Sun") as DirectionalLight3D
		assert_eq(sun.shadow_enabled, h <= ViewEnvelope.SHADOW_MAX_HEIGHT, "Schatten nur nah")
		assert_almost_eq(world.look.stage_f, float(i), 1e-3, "Höhen-Look %d" % i)
		assert_gt(world.look.stage_f, prev_stage)
		prev_stage = world.look.stage_f
	assert_lt(world.look.sky_colors()[0].v, top_day.v * 0.3, "400 km: dunkler Himmel")
	# Paket W3: Himmel beginnt am abgesenkten Horizont der Erdkugel, der Boden verschwindet vor
	# der Fernebene im Dunst in genau der Horizontfarbe des Himmels (keine Kante, kein Streifen).
	var sky: ShaderMaterial = world.environment.environment.sky.sky_material as ShaderMaterial
	var top_h: float = ViewEnvelope.knot(ViewEnvelope.knot_count() - 1, 0)
	var dip: float = sky.get_shader_parameter("horizon_dip")
	assert_almost_eq(dip, ViewEnvelope.horizon_dip(top_h), 1e-3)
	var ground: ShaderMaterial = world.renderer.ground_material()
	var haze: Vector2 = ground.get_shader_parameter("far_haze")
	assert_almost_eq(haze.y, _cam().far * ViewEnvelope.HAZE_TO, _cam().far * 1e-4, "Dunst vor Fern")
	var haze_col: Color = ground.get_shader_parameter("haze_color")
	assert_eq(haze_col, world.look.sky_colors()[1], "Dunstfarbe")
	assert_eq(_streamer().radius, 0.0, "aus der Höhe keine Einzelbäume")
	world.debug_action("teleport_base")
	assert_false(world.rig.is_flying(), "Teleport landet")
	assert_almost_eq(world.rig.current_eye_height(), ViewEnvelope.EYE_HEIGHT, 1e-6)


func test_sun_brightness_matches_with_and_without_shadows() -> void:
	world._process(0.016)
	var sun: DirectionalLight3D = world.get_node("Sun") as DirectionalLight3D
	assert_true(sun.shadow_enabled, "zu Fuß mit Schatten")
	var with_shadow: float = sun.light_energy
	world.look.set_shadows(false)
	assert_false(sun.shadow_enabled)
	assert_almost_eq(
		sun.light_energy, with_shadow * WorldLook.NO_SHADOW_SUN_GAIN, 1e-6, "Ausgleich"
	)
	world.look.set_shadows(true)
	assert_almost_eq(sun.light_energy, with_shadow, 1e-6)


func test_sky_shells_follow_altitude() -> void:
	world._process(0.016)
	assert_false(world.shells.clouds.visible, "zu Fuß keine Wolkenschicht")
	assert_false(world.shells.atmosphere.visible)
	GameManager.session.state.felled = GameManager.defs.zoom_thresholds()[8] * 0.5
	world.sync(true)
	world.rig.set_flying(true)
	world.rig.set_height(400000.0)
	world._process(0.016)
	assert_true(world.shells.clouds.visible, "Orbit: Wolken")
	assert_true(world.shells.atmosphere.visible, "Orbit: Atmosphärensaum")
	var gm: ShaderMaterial = world.renderer.ground_material()
	assert_almost_eq(gm.get_shader_parameter("cloud_shadow") as float, 1.0, 1e-6)
	assert_almost_eq(gm.get_shader_parameter("limb_haze") as float, 1.0, 1e-6)
	assert_almost_eq(
		gm.get_shader_parameter("cloud_clear_radius") as float,
		minf(world.renderer.clear_radius, 1e30),
		1.0,
		"Wolken kennen die Rodung"
	)


func test_pitch_is_clamped() -> void:
	world.rig.set_look(0.0, deg_to_rad(120.0))
	assert_almost_eq(rad_to_deg(world.rig.pitch), PlayerRig.PITCH_MAX, 1e-3)
	world.rig.set_look(0.0, deg_to_rad(-120.0))
	assert_almost_eq(rad_to_deg(world.rig.pitch), PlayerRig.PITCH_MIN, 1e-3)


func test_mouse_look_only_when_captured_and_enabled() -> void:
	var yaw0: float = world.rig.yaw
	world.rig.look_by(Vector2(100.0, 0.0))
	assert_lt(world.rig.yaw, yaw0, "Maus nach rechts dreht nach rechts")
	var pitch0: float = world.rig.pitch
	world.rig.look_by(Vector2(0.0, 50.0))
	assert_lt(world.rig.pitch, pitch0, "Maus nach unten senkt den Blick")
	world.rig.invert_y = true
	pitch0 = world.rig.pitch
	world.rig.look_by(Vector2(0.0, 50.0))
	assert_gt(world.rig.pitch, pitch0, "Y umgekehrt")


func test_inspector_bribed_in_reach() -> void:
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 1
	st.inspector_visible_s = 10.0
	GameManager.flush_events()
	world.sync()
	assert_true(world.inspector.visible, "Figur erscheint")
	assert_gt(
		world.inspector.position.distance_to(world.rig.motion.pos), 8.0, "kommt aus der Ferne"
	)
	world.inspector.place(world.rig.motion.pos, world.rig.forward(), 2.5)
	var to: Vector3 = (
		world.inspector.global_position + Vector3(0.0, 1.2, 0.0) - _cam().global_position
	)
	world.rig.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	watch_signals(world)
	assert_true(world.has_target(), "Prüfer ist ein Ziel")
	assert_true(world.use_tool(), "Schlag auf den Prüfer = Bestechung")
	assert_signal_emitted(world, "inspector_feedback")
	assert_gt(st.inspector_bonus_s, 0.0, "Bonus läuft")
	assert_false(world.inspector.visible, "Figur verschwindet")
	assert_eq(st.clicks, 0, "kein Baum-Schlag")


func test_event_panel_inspector_bonus_and_resistance() -> void:
	var panel: EventPanel = main.get_node("UI/EventPanel") as EventPanel
	var st: GameState = GameManager.session.state
	panel.refresh()
	assert_false(panel.is_inspector_shown())
	assert_false(panel.is_resistance_shown())
	st.inspector_visible_s = 5.0
	panel.refresh()
	assert_true(panel.is_inspector_shown())
	panel.bribe_button().pressed.emit()
	assert_false(panel.is_inspector_shown(), "nach der Bestechung")
	assert_true(panel.is_bonus_shown())
	st.resistance_kind = GameManager.defs.resistance.kinds[0].id
	st.capital = 0.0
	panel.refresh()
	assert_true(panel.is_resistance_shown())
	assert_true(panel.pay_button().disabled, "zu wenig Geld")
	st.capital = 1e9
	panel.refresh()
	assert_false(panel.pay_button().disabled)
	panel.pay_button().pressed.emit()
	assert_eq(st.resistance_kind, "", "bezahlt")
	assert_false(panel.is_resistance_shown())


## Paket Q (M8): Unter Klemmbrett und Esc-Menü ist das Ego-Werkzeug aus, danach wieder da.
func test_menus_hide_the_held_tool() -> void:
	var tool: HeldTool = world.rig.held_tool()
	var overview: ClipboardView = main.get("overview") as ClipboardView
	main.call("_process", 0.016)
	assert_true(tool.visible, "zu Fuß in der Hand")
	overview.set_open(true)
	main.call("_process", 0.016)
	assert_false(tool.visible, "unter dem Klemmbrett aus")
	overview.set_open(false)
	main.call("_process", 0.016)
	assert_true(tool.visible, "danach wieder in der Hand")
	world.rig.set_tool_hidden(true)
	main.call("_process", 0.016)
	assert_false(tool.visible, "Endsequenz bleibt aus")
	world.rig.set_tool_hidden(false)


func test_dialogs_and_shop_free_the_mouse() -> void:
	var dialog: OfflineDialog = main.get_node("UI/OfflineDialog") as OfflineDialog
	assert_false(dialog.visible, "neues Spiel: kein Dialog")
	var st: GameState = GameManager.session.state
	st.bought["p1"] = 10
	var r: Simulation.OfflineResult = GameManager.session.sim.integrate_offline(st, 9000.0)
	main.call("show_offline_dialog", r)
	assert_true(dialog.visible)
	assert_false(world.input_enabled, "Welt nimmt keine Eingaben an")
	assert_false(world.rig.controls_enabled, "keine Bewegung")
	assert_false(main.call("wants_captured_mouse") as bool, "Maus frei")
	dialog.close()
	assert_true(world.input_enabled)
	assert_true(main.call("wants_captured_mouse") as bool, "wieder gefangen")
	var tree: SkillTreeView = main.get_node("UI/SkillTree") as SkillTreeView
	tree.toggle()
	assert_true(tree.is_open)
	assert_false(world.input_enabled, "Wachstumsstrategie offen: Welt ruht")
	assert_false(main.call("wants_captured_mouse") as bool)
	tree.toggle()
	assert_true(world.input_enabled)
	var board: ClipboardView = main.find_child("ClipboardView", true, false) as ClipboardView
	board.set_open(true)
	assert_false(world.input_enabled, "Klemmbrett offen: Welt ruht")
	board.set_open(false)
	assert_true(world.input_enabled)


func test_ground_hit_distance_on_curved_earth() -> void:
	var t: float = ForestRenderer.ground_hit_distance(Vector3(0, 400000.0, 0), Vector3.DOWN)
	assert_almost_eq(t, 400000.0, 0.5, "senkrecht nach unten")
	var flat: float = ForestRenderer.ground_hit_distance(Vector3(9e5, 10.0, 0), Vector3.DOWN)
	assert_almost_eq(flat, 10.0, 1e-3, "Kugel unter dem Strahl-Ursprung")
	var horizon: Vector3 = Vector3(1.0, -0.001, 0.0).normalized()
	var far: float = ForestRenderer.ground_hit_distance(Vector3(0, 400000.0, 0), horizon)
	assert_eq(far, -1.0, "am Erdrand vorbei")
	assert_eq(ForestRenderer.ground_hit_distance(Vector3(0, 10, 0), Vector3.UP), -1.0)


func test_scale_bar_from_height() -> void:
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	world._process(1.0)
	assert_false(hud.is_scale_shown(), "zu Fuß kein Maßstab")
	GameManager.session.state.felled = 6.0e5
	world.sync(true)
	world.rig.set_flying(true)
	world.rig.set_height(300.0)
	world.rig.set_look(0.0, deg_to_rad(-35.0))
	world._process(1.0)
	assert_true(hud.is_scale_shown(), "300 m: Maßstab")
	assert_eq(world.scale_info().z, world.renderer.tile_size(1), "Waldstück = Kachel")
	var bar: ScaleBar = main.find_child("ScaleBar", true, false) as ScaleBar
	assert_gt(bar.bar_length(), 0.0)
	var before: String = bar.unit_text()
	TranslationServer.set_locale("de" if TranslationServer.get_locale().begins_with("en") else "en")
	hud._notification(Control.NOTIFICATION_TRANSLATION_CHANGED)
	assert_ne(bar.unit_text(), before, "Maßstab folgt der Sprache")
	TranslationServer.set_locale("de")
	hud._notification(Control.NOTIFICATION_TRANSLATION_CHANGED)


func test_tiles_and_ground_follow_progress() -> void:
	var r: ForestRenderer = world.renderer
	world.rig.set_flying(true)
	world.rig.set_height(300.0)
	world._process(0.016)
	# M5.5 Teil 6: Block-Inhalte entstehen im Worker-Thread; flush wartet auf sie.
	r.flush()
	assert_eq(r.pending_tile_blocks(), 0)
	var before: int = r.visible_tiles(0)
	assert_gt(before, 0, "Kacheln um die Kamera")
	GameManager.session.state.felled = 1.7e6
	world.sync(true)
	assert_lt(r.visible_tiles(0), before, "Rodung frisst Kacheln")
	var c: float = r.conc.world_felled(1.7e6)
	assert_almost_eq(r.clear_radius, r.pattern.clear_radius(c + r.start_trees()), 1e-6)
	GameManager.session.state.felled = 3.9e11
	world.sync(true)
	for level: int in r.tiles.size():
		assert_eq(r.visible_tiles(level), 0, "am Ende kein Wald mehr")
	assert_eq(r.standing_count(), 0)


func test_tool_follows_click_tool_level() -> void:
	assert_eq(world.rig.held_tool().level, 0, "Start: Zahnstocher")
	assert_eq(world.rig.held_tool().tool_id, "toothpick")
	assert_eq(world.reach(), GameWorld.REACH_AXE)
	var last: int = GameManager.defs.tools.size() - 1
	GameManager.session.state.tool_level = last
	world.sync()
	assert_eq(world.rig.held_tool().level, last)
	assert_eq(world.rig.held_tool().style, ToolSwing.Style.SAW, "zuletzt die Kettensäge")
	assert_eq(world.reach(), GameWorld.REACH_SAW)


func test_mood_follows_progress() -> void:
	var env: Environment = world.environment.environment
	world._process(0.016)
	var sat_start: float = env.adjustment_saturation
	assert_true(env.adjustment_enabled, "Sättigung wird gesteuert")
	assert_almost_eq(
		sat_start,
		(
			WorldMood.SATURATION_START
			* WorldLook.SATURATION_GAIN
			* WorldLook.TM_SATURATION[GraphicsQuality.new().index()]
		),
		1e-3
	)
	var fog_start: Color = env.fog_light_color
	GameManager.session.state.felled = 1e10
	world.sync(true)
	world._process(0.016)
	assert_lt(env.adjustment_saturation, sat_start, "später entsättigt")
	assert_ne(env.fog_light_color, fog_start, "Smog färbt den Dunst")


func test_lod_toggle_refreshes_near_trees_at_once() -> void:
	# Um den Start liegt das Betriebsgelände ohne Bäume: an die Waldkante stellen.
	var spot: PackedFloat64Array = world.front_position()
	world.teleport(spot[0], spot[1], spot[2])
	world._process(0.016)
	assert_gt(_streamer().near_count(), 0, "zu Fuß: Nah-Modelle aktiv")
	world.renderer.set_lod_enabled(false)
	assert_eq(_streamer().near_count(), 0, "ohne LOD sofort keine Nah-Modelle")
	world.renderer.set_lod_enabled(true)
	assert_gt(_streamer().near_count(), 0, "mit LOD sofort wieder da")


func test_save_keeps_player_and_hand_felled_trees() -> void:
	GameManager.session.state.tool_level = 7
	world.sync()
	var t: ForestCells.TreeInfo = _approach()
	for _i: int in 12:
		world.use_tool()
	assert_false(_streamer().is_standing(t))
	world.rig.set_look(1.25, 0.0)
	world.sync()
	var st: GameState = GameManager.session.state
	var pw: PackedFloat64Array = world.player_world()
	assert_almost_eq(st.host().x, pw[0], 1e-3)
	assert_almost_eq(st.host().yaw, 1.25, 1e-6)
	var text: String = SaveCodec.serialize(st, 1000.0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, GameManager.defs, 1000.0)
	assert_true(back.ok, back.error)
	GameManager.start_with_state(back.state, false)
	await get_tree().process_frame
	var pw2: PackedFloat64Array = world.player_world()
	assert_almost_eq(pw2[0], pw[0], 1e-3, "Spieler steht wieder dort")
	assert_almost_eq(world.rig.yaw, 1.25, 1e-6)
	assert_false(_streamer().is_standing(t), "der gefällte Baum bleibt weg")
	assert_almost_eq(world.renderer.felled_trees, 0.0, 1e-6, "Front unverändert")


# --- Gelände (M5.5 Teil 2) -------------------------------------------------------------


func test_terrain_in_the_world() -> void:
	var t: Terrain = world.renderer.terrain
	# Am Hang (Ort aus tools/terrain_stats.gd): Füße auf dem Gelände, Augenhöhe 1,7 m.
	var wx: float = -631.0
	var wz: float = 642.0
	world.teleport(wx, wz, 0.0)
	await get_tree().process_frame
	var h: float = t.height(wx, wz)
	assert_gt(absf(h), 0.5, "nicht eben")
	assert_almost_eq(world.rig.motion.pos.y, h, 0.05, "Füße auf dem Gelände")
	assert_almost_eq(world.rig.current_eye_height(), ViewEnvelope.EYE_HEIGHT, 0.05)
	# Boden-Strahl zu Fuß trifft das Gelände, nicht die Ebene y = 0.
	var eye: Vector3 = _cam().global_position
	var near: ForestRenderer.Pick = world.renderer.pick(eye, Vector3.DOWN, 5.0)
	assert_eq(near.kind, ForestRenderer.PickKind.GROUND)
	assert_almost_eq(near.distance, ViewEnvelope.EYE_HEIGHT, 0.05, "Boden zu Fuß")
	# Bäume in der Nähe stehen auf der Geländehöhe.
	for tree: ForestCells.TreeInfo in _streamer().standing_near(world.rig.motion.pos, 20.0, 8):
		var base: Vector3 = _streamer().local_of(tree)
		assert_almost_eq(base.y, t.height(tree.wx, tree.wz), 0.1, "Baum auf dem Hang")
	# Clipmap, Wasser und Gras folgen der Kamera; Gras nur zu Fuß.
	var cm: TerrainClipmap = world.renderer.clipmap()
	var lv0: MeshInstance3D = cm.get_child(0) as MeshInstance3D
	assert_lt(Vector2(lv0.position.x - eye.x, lv0.position.z - eye.z).length(), 4.0)
	assert_true(world.renderer.water().visible, "Wasserspiegel zu Fuß")
	assert_true(world.renderer.grass().visible, "Gras zu Fuß")
	world.rig.set_flying(true)
	world.rig.set_height(120.0)
	await get_tree().process_frame
	assert_false(world.renderer.grass().visible, "kein Gras aus 120 m")
	assert_almost_eq(world.rig.current_eye_height(), 120.0, 0.05, "Höhe über Grund")
	world.rig.set_flying(false)


## M5.5 Teil 6: Grafik „Niedrig“ kürzt den Einzelbaum-Radius auf 240 m, schaltet Schatten und
## Gras ab und lässt ferne Crews in Stop-Motion laufen; „Hoch“ stellt alles wieder her.
func test_low_quality_applies_to_the_world() -> void:
	main.call("apply_quality", GraphicsQuality.of(GraphicsQuality.LOW))
	await get_tree().process_frame
	assert_almost_eq(_streamer().radius, GraphicsQuality.LOW_TREES_RADIUS, 0.5, "240 m zu Fuß")
	assert_false(world.renderer.grass().visible, "kein Gras")
	assert_false(world.look.sun.shadow_enabled, "keine Schatten")
	assert_true(world.crews.stop_motion)
	assert_eq(_streamer().near_radius, GraphicsQuality.LOW_NEAR_RADIUS)
	assert_eq((main.get_node("UI/PauseMenu") as PauseMenu).settings.quality.level, "low")
	main.call("apply_quality", GraphicsQuality.new())
	await get_tree().process_frame
	assert_almost_eq(_streamer().radius, ViewEnvelope.TREES_RADIUS, 0.5)
	assert_true(world.renderer.grass().visible)
	assert_true(world.look.sun.shadow_enabled)
	assert_false(world.crews.stop_motion)


## M5.5 Teil 6: Kachel-Blöcke entstehen im Worker-Thread und erscheinen nach wenigen Bildern
## von selbst (ohne flush), höchstens drei je Bild.
func test_tile_blocks_build_in_worker_threads() -> void:
	var r: ForestRenderer = world.renderer
	world.rig.set_flying(true)
	world.rig.set_height(300.0)
	r.clear_all()
	world._process(0.016)
	assert_gt(r.pending_tile_blocks(), 0, "Blöcke in Arbeit")
	var frames: int = 0
	while r.pending_tile_blocks() > 0 and frames < 600:
		await get_tree().process_frame
		world._process(0.016)
		frames += 1
	assert_eq(r.pending_tile_blocks(), 0, "alle Blöcke übernommen (%d Bilder)" % frames)
	assert_gt(r.visible_tiles(0), 0, "Kacheln stehen")


## Konzept 0c.10 (grüner Riesenquader in Nahsicht): an Frontpositionen ist keine Baumgruppen-
## Kachel näher als die Einzelbaum-Reichweite sichtbar – auch nach Laufen, Fahrzeughöhe und mit
## Grafik „Niedrig“ (kleinerer Einzelbaum-Radius).
func test_no_tile_inside_single_tree_range_at_the_front() -> void:
	var st: GameState = GameManager.session.state
	for felled: float in [6000.0, 6.0e5, 2.0e7]:
		st.felled = felled
		world.sync(true)
		for theta: float in [0.6, -1.9]:
			world.rig.place(Vector3.ZERO, 0.0)
			var p: PackedFloat64Array = world.front_position(theta)
			world.teleport(p[0], p[1], p[2])
			world.renderer.flush()
			var eye: Vector3 = _cam().global_position
			var reach: float = _streamer().radius
			assert_gt(
				world.renderer.nearest_visible_tile(eye),
				reach * 0.95,
				"gefällt %.0f, θ %.1f: Kachel außerhalb von %.0f m" % [felled, theta, reach]
			)
	# Grafik „Niedrig“ und ein paar Schritte vorwärts.
	main.call("apply_quality", GraphicsQuality.of(GraphicsQuality.LOW))
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	it.sprint = true
	world.rig.set_flying(true)
	for _i: int in 30:
		world.rig.move(it, 0.5)
		world.call("_apply_view")
	world.renderer.flush()
	assert_gt(
		world.renderer.nearest_visible_tile(_cam().global_position),
		_streamer().radius * 0.95,
		"nach dem Laufen mit Grafik Niedrig"
	)


## Konzept 3.2b: Kerbe/Fortschritt am bearbeiteten Baum, Baum reserviert und eigens gezeichnet,
## nach dem Fall wieder freigegeben; Fortschritt landet am Fadenkreuz.
func test_chop_target_shows_notch_until_the_tree_falls() -> void:
	var t: ForestCells.TreeInfo = _approach_heavy()
	assert_not_null(t)
	var tph: float = GameManager.session.strike_share(t)
	var hits: int = ChopState.hits_to_fall(tph)
	assert_gt(hits, 1, "K1 braucht mehrere Hiebe")
	assert_true(world.use_tool())
	assert_gt(world.chop.progress(), 0.0, "Kerbe nach dem ersten Hieb")
	assert_true(_streamer().reserved.has(t.key()), "Baum eigens gezeichnet")
	world.call("_process", 0.016)
	var cross: Crosshair = main.find_child("Crosshair", true, false) as Crosshair
	assert_almost_eq(cross.progress, world.chop.progress(), 1e-6, "Ring am Fadenkreuz")
	for _i: int in hits + 2:
		if not _streamer().is_standing(t):
			break
		world.use_tool()
	assert_false(_streamer().is_standing(t), "Baum gefallen")
	assert_eq(world.chop.progress(), 0.0, "Ziel freigegeben")
	assert_false(_streamer().reserved.has(t.key()))


## Kompakte Welt (M5.5b Teil 3): vorgebaute Werkssiedlung mit Verwaltung, Kantine, Tankstelle,
## Händler, Straßen und Zufahrt; dort steht kein Baum.
func test_settlement_is_built_and_treeless() -> void:
	var s: Settlement = world.fleet_view.settlement
	assert_not_null(s)
	for n: String in ["Admin", "Canteen", "GasStation", "Trader", "WaterTower", "Billboard"]:
		assert_not_null(s.node_of(n), "%s steht" % n)
	assert_gte(s.building_names().size(), 10, "Siedlung mit Arbeiterhäusern")
	assert_gt(s.tile_count("road_straight_8m"), 20, "Straßen und Zufahrt")
	assert_eq(s.tile_count("road_crossing_8m"), 1, "eine Kreuzung")
	assert_gt(s.tile_count("prop_street_lamp"), 4)
	var c: Vector2 = Terrain.PAD_CENTER
	var any: Callable = func(_t: ForestCells.TreeInfo) -> bool: return true
	assert_eq(world.renderer.cells.trees_in_radius(c.x, c.y, 45.0, any).size(), 0, "kein Baum")
	var access: Array = world.renderer.cells.trees_in_radius(c.x, 90.0, 4.0, any)
	assert_eq(access.size(), 0, "Zufahrt frei")
	var admin: Node3D = s.node_of("Admin")
	assert_almost_eq(admin.global_position.y, 0.0, 0.01, "auf ebener Fläche")
	# Paket B11: Siedlung = Kulisse. Geschlossene Hüllen (keine Innenräume, keine Türen); Crews,
	# Fahrzeuge und der Spieler meiden den ganzen Grundriss.
	assert_false(s.is_walkable("Admin"), "Verwaltung ohne Innenraum")
	assert_eq(s.interior_model("Admin"), "")
	var p: Vector3 = admin.global_position
	var box: AABB = VehicleModels.visible_bounds(admin)
	var mid: Vector3 = p + admin.global_transform.basis * box.get_center()
	var at: Vector2 = Vector2(mid.x, mid.z)
	assert_true(WallBoxes.hits(world.walls_near(mid, 4.0), at, 0.3), "Crews: Grundriss")
	assert_true(WallBoxes.hits(world.body_walls_near(mid, 4.0), at, 0.3), "Spieler: Hülle")
	assert_true(InteriorLayout.shared().has("watchtower_climb"), "Wachturm bleibt begehbar")
	assert_false(InteriorLayout.shared().has("town_admin_open"), "Interior-Manifest ohne Siedlung")


## Paket P: Im Freiflug ist die Ego-Hand (Werkzeug) unsichtbar, beim Landen wieder da.
func test_tool_hidden_while_flying() -> void:
	var rig: PlayerRig = world.rig
	assert_true(rig.held_tool().visible, "zu Fuß sichtbar")
	rig.set_flying(true)
	assert_false(rig.held_tool().visible, "im Freiflug unsichtbar")
	rig.set_flying(false)
	assert_true(rig.held_tool().visible, "nach dem Landen wieder sichtbar")


# --- Weltgrenze (User-Entscheidung Weltgrenze 2026-12-05) ---------------------------------


func test_border_pushes_player_back_softly() -> void:
	var b: WorldBorder = world.border_view.border
	var lim: float = b.limit_at(0.0)
	world.teleport(lim + 300.0, 0.0, 0.0)
	world.rig.move(PlayerMotion.Intent.new(), 1.0 / 60.0)
	assert_true(world.rig.border_pushed, "Zurückschieben aktiv")
	var first: float = world.player_world()[0]
	assert_lt(first, lim + 300.0)
	assert_gt(first, lim - 5.0, "sanft: bleibt knapp hinter der Grenze statt zu springen")
	for i: int in 300:
		world.rig.move(PlayerMotion.Intent.new(), 1.0 / 60.0)
	var p: PackedFloat64Array = world.player_world()
	assert_true(b.is_inside(p[0], p[1]), "nach kurzer Zeit wieder innerhalb")


func test_border_holds_back_fast_flight() -> void:
	var b: WorldBorder = world.border_view.border
	var lim: float = b.limit_at(0.0)
	world.rig.set_flying(true)
	world.teleport(lim - 100.0, 0.0, 0.0)
	world.rig.set_height(200.0)
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	it.sprint = true
	world.rig.set_look(PI * 0.5, 0.0)
	var worst: float = 0.0
	for i: int in 240:
		world.rig.move(it, 1.0 / 60.0)
		var p: PackedFloat64Array = world.player_world()
		worst = maxf(worst, Vector2(p[0], p[1]).length() - b.limit_toward(p[0], p[1]))
	assert_lt(worst, WorldBorder.OVERSHOOT_CAP + 1.0, "kein Durchbrechen, auch nicht im Flug")


func test_border_fence_and_hint_exist() -> void:
	assert_not_null(world.border_view)
	assert_gt(world.border_view.get_child_count(), 3, "Pfosten, Band, Schilder, Beschriftung")
	var got: Array[String] = []
	world.border_view.hint.connect(func(k: String) -> void: got.append(k))
	var b: WorldBorder = world.border_view.border
	world.teleport(b.limit_at(0.0) - 20.0, 0.0, 0.0)
	world.border_view._process(1.0)
	assert_eq(got, ["HINT_BORDER"])


func test_load_outside_border_lands_on_valid_point() -> void:
	var st: GameState = GameManager.session.state
	var b: WorldBorder = world.border_view.border
	var me: PlayerState = st.host()
	me.x = 50000.0
	me.z = -20000.0
	world._adopt_state(st)
	var p: PackedFloat64Array = world.player_world()
	assert_true(b.is_inside(p[0], p[1]), "Spieler liegt nach dem Laden innerhalb")

class_name SmokeWorldChecks
extends RefCounted
## Teil des Smoke-Tests (tools/smoke_test.gd), ausgelagert in der M5.5-Fix-Runde: Gelände und
## Widerstände in der laufenden Hauptszene. Meldet über die Prüf-Funktionen des Smoke-Tests.

var _node: Node
var _check: Callable
var _ok: Callable


func _init(node: Node, check: Callable, ok: Callable) -> void:
	_node = node
	_check = check
	_ok = ok


## Gelände (M5.5 Teil 2): am Hang stehen die Füße auf dem Boden, im Flussarm nahe dem Start
## schwimmt man (Augen knapp über dem Wasser), Laufen folgt dem Gelände.
func check_terrain(world: GameWorld) -> void:
	var t: Terrain = world.renderer.terrain
	var rig: PlayerRig = world.rig
	var wet: Vector2 = Vector2.INF
	var hill: Vector2 = Vector2.INF
	for i: int in 720:
		var a: float = TAU * i / 720.0
		var p: Vector2 = Vector2(cos(a), sin(a)) * 600.0
		if wet == Vector2.INF and t.water_depth(p.x, p.y) > PlayerMotion.SWIM_DEPTH + 0.3:
			wet = p
		if hill == Vector2.INF and t.slope_deg(p.x, p.y) > 4.0 and t.water_depth(p.x, p.y) == 0.0:
			hill = p
	if _check.call(hill != Vector2.INF, "Hang nahe dem Start gefunden") as bool:
		world.teleport(hill.x, hill.y, 0.3)
		await _node.get_tree().process_frame
		var h: float = t.height(hill.x, hill.y)
		_check.call(absf(rig.motion.pos.y - h) < 0.05, "Füße auf dem Hang (%.1f m)" % h)
		_check.call(
			absf(rig.current_eye_height() - ViewEnvelope.EYE_HEIGHT) < 0.05, "Augenhöhe am Hang"
		)
		Input.action_press("move_forward")
		for _i: int in 20:
			await _node.get_tree().process_frame
		Input.action_release("move_forward")
		var fx: float = world.origin.world_x(rig.motion.pos)
		var fz: float = world.origin.world_z(rig.motion.pos)
		_check.call(
			(
				(
					absf(rig.motion.pos.y - rig.motion.floor_at(rig.motion.pos.x, rig.motion.pos.z))
					< 0.1
				)
				or not rig.motion.on_ground
			),
			"Laufen folgt dem Gelände"
		)
		_check.call(Vector2(fx - hill.x, fz - hill.y).length() > 0.3, "am Hang gelaufen")
	if _check.call(wet != Vector2.INF, "Flussarm nahe dem Start gefunden") as bool:
		world.teleport(wet.x, wet.y, 0.0)
		rig.move(PlayerMotion.Intent.new(), 1.0 / 60.0)
		await _node.get_tree().process_frame
		_check.call(rig.motion.swimming, "im Flussarm: schwimmen")
		var eye_y: float = rig.motion.pos.y + ViewEnvelope.EYE_HEIGHT
		_check.call(absf(eye_y - Terrain.WATER_LEVEL) < 0.5, "Augen knapp über dem Wasser")
	_ok.call("Gelände: Hang, Flussarm, Schwimmen")


## Dschungel-Gelände (Playtest-Runde 2, Paket W2): Wasserfall-Set und Deko sind gebaut, im
## Nebenfluss steht das Wasser auf Höhe des Bachs (nicht des großen Flusses), an einer
## Karstnadel bleibt der Spieler stehen.
func check_jungle(world: GameWorld) -> void:
	var t: Terrain = world.renderer.terrain
	var rig: PlayerRig = world.rig
	var water: JungleWater = world.renderer.jungle_water()
	var props: JunglePropsView = world.renderer.jungle_props()
	if t.map != null:
		# Blender-Karte: kein Formel-Nebenfluss; die Fälle kommen aus dem Manifest (Waterfalls).
		_check.call(Waterfalls.of(t).size() == t.map.falls.size(), "Karten-Wasserfälle gesetzt")
		_check.call(water != null and not water.visible, "Formel-Bachband aus (Karte)")
	else:
		_check.call(water != null and water.placed.size() > 10, "Wasserfall-Set gesetzt")
	_check.call(props != null and props.data.props.size() > 100, "Dschungel-Deko gesetzt")
	if t.map == null:
		var f: Tributary.Fall = t.trib.falls()[1]
		var up: Vector2 = t.trib.point(f.a + 30.0)
		world.teleport(up.x, up.y, 0.0)
		rig.move(PlayerMotion.Intent.new(), 1.0 / 60.0)
		await _node.get_tree().process_frame
		var lvl: float = t.water_level_at(up.x, up.y)
		_check.call(lvl > f.bottom + 1.0, "Nebenfluss oberhalb des Falls (%.1f m)" % lvl)
		_check.call(
			rig.motion.pos.y >= lvl - PlayerMotion.SWIM_DEPTH - 0.05,
			"im Nebenfluss: Füße nicht unter dem Bach-Spiegel"
		)
	var needle: JungleProps.Prop = null
	for p: JungleProps.Prop in props.data.props:
		if p.model.begins_with("karst"):
			needle = p
			break
	if _check.call(needle != null, "Karstnadel gefunden") as bool:
		var start: Vector2 = Vector2(needle.x + needle.hit + 4.0, needle.z)
		# Blick nach −X (zur Nadel).
		world.teleport(start.x, start.y, PI * 0.5)
		await _node.get_tree().process_frame
		Input.action_press("move_forward")
		for _i: int in 90:
			await _node.get_tree().process_frame
		Input.action_release("move_forward")
		var fx: float = world.origin.world_x(rig.motion.pos)
		var fz: float = world.origin.world_z(rig.motion.pos)
		var d: float = Vector2(fx - needle.x, fz - needle.z).length()
		_check.call(d > needle.hit, "an der Karstnadel gestoppt (%.1f m)" % d)
	_ok.call("Dschungel: Wasserfall-Set, Nebenfluss, Karstnadel")


## Widerstände in der laufenden Hauptszene: Beginn über den Zufalls-Timer (Karte und
## Ticker-Meldung), Beilegen per Button (Ticker-Meldung zum Ende), Art mit Ablaufzeit.
func resistance(main: Node) -> void:
	GameManager.start_new(false)
	# Startmeldung des Zahnstochers (M5.6b) abräumen, damit der Widerstand vorne steht.
	while GameManager.session.ticker.pending() > 0:
		GameManager.session.ticker.next_key(0)
	var st: GameState = GameManager.session.state
	var panel: EventPanel = main.find_child("EventPanel", true, false) as EventPanel
	var bar: TickerBubble = main.find_child("NewsTicker", true, false) as TickerBubble
	var started: Array[String] = []
	var ended: Array[String] = []
	var on_change: Callable = func(s_id: String, e_id: String) -> void:
		if s_id != "":
			started.append(s_id)
		if e_id != "":
			ended.append(e_id)
	GameManager.resistance_changed.connect(on_change)
	st.bought["p3"] = 1
	st.resistance_next_s = 0.3
	var waited: int = 0
	while st.resistance_kind == "" and waited < 300:
		await _node.get_tree().process_frame
		waited += 1
	await _node.get_tree().process_frame
	var kind: Defs.ResistanceKindDef = GameManager.defs.get_resistance_kind(st.resistance_kind)
	_check.call(kind != null and started.size() == 1, "Widerstand beginnt über den Timer")
	_check.call(panel.is_resistance_shown(), "Widerstandskarte sichtbar")
	bar.clear()
	bar.advance(0.0)
	var first_key: String = bar.visible_keys()[0] if not bar.visible_keys().is_empty() else ""
	_check.call(
		kind != null and first_key == kind.ticker_key, "Ticker meldet den Widerstand zuerst"
	)
	# Skilltree schon frei, damit dessen Konzern-Meldung die Ticker-Reihenfolge nicht stört.
	st.progress.tree_unlocked = true
	st.capital = 1e9
	panel.refresh()
	panel.pay_button().pressed.emit()
	_check.call(st.resistance_kind == "" and not panel.is_resistance_shown(), "Beilegen per Button")
	_check.call(ended.size() == 1, "Ende des Widerstands gemeldet")
	bar.clear()
	bar.advance(0.0)
	var settled: String = bar.visible_keys()[0] if not bar.visible_keys().is_empty() else ""
	_check.call(kind != null and settled == kind.settled_ticker_key, "Ticker meldet das Beilegen")
	var paid_text: String = tr(kind.name_key) if kind != null else "-"
	# Eine Art mit Ablaufzeit erledigt sich von selbst.
	var timed: Defs.ResistanceKindDef = null
	for k: Defs.ResistanceKindDef in GameManager.defs.resistance.kinds:
		if k.duration_s > 0.0 and timed == null:
			timed = k
	if _check.call(timed != null, "Widerstandsart mit Ablaufzeit vorhanden") as bool:
		GameManager.session.sim.start_resistance(st, timed.id)
		st.resistance_left_s = 0.5
		waited = 0
		while st.resistance_kind != "" and waited < 300:
			await _node.get_tree().process_frame
			waited += 1
		_check.call(st.resistance_kind == "", "%s erledigt sich von selbst" % timed.id)
		_check.call(ended.has(timed.id), "Ablauf gemeldet")
	GameManager.resistance_changed.disconnect(on_change)
	_ok.call(
		(
			"Widerstände: „%s“ begonnen, Ticker, per Button beigelegt; %s nach Ablaufzeit beendet"
			% [paid_text, timed.id if timed != null else "-"]
		)
	)


## Handholz (M5.7 Teil 2b; seit Playtest-Runde 2, Paket A, per Blick und Taste E): Der gerade
## gefällte Stamm liegt am Stumpf und bleibt ohne Taste liegen (Automatik standardmäßig aus); der
## Bot schaut ihn an, der Hinweis „E – Aufheben“ steht neben dem Fadenkreuz, E hebt ihn auf (er
## fliegt sichtbar auf die Trage). Am Händlerstand verkauft erst E: Die Stämme fliegen auf die
## Waage, die Waage wiegt, der Erlös erscheint. Danach sind der Stand und ein Gebäude der Siedlung
## Wände (Playtest-Rückmeldung 2026-11-30); am Ende steht der Spieler wieder am Ausgangsort.
func check_hand_logs(world: GameWorld, hud: Hud, capital_before: float) -> void:
	var st: GameState = GameManager.session.state
	var me: PlayerState = st.player(GameManager.local_player())
	_check.call(st.capital == capital_before, "Fällen zahlt noch nichts (Stamm zum Händler)")
	world.sync()
	await _node.get_tree().process_frame
	_check.call(me.logs.is_empty(), "ohne Taste nichts aufgehoben (Automatik standardmäßig aus)")
	var pw0: PackedFloat64Array = world.player_world()
	var piles: LogPiles = st.progress.piles
	var near: int = LogCommands.nearest_pile(piles, Vector2(pw0[0], pw0[1]), 4.0)
	var log_at: Vector2 = LogCommands.pile_pos(piles, near)
	if not _check.call(log_at.is_finite(), "Polter am Stumpf in Reichweite") as bool:
		return
	var aim: Vector3 = world.interact.log_point(log_at) - world.rig.camera().global_position
	world.rig.set_look(atan2(-aim.x, -aim.z), atan2(aim.y, Vector2(aim.x, aim.z).length()))
	world.interact.probe()
	_check.call(
		world.interact.prompt.action == Interaction.Action.PICKUP,
		"Fadenkreuz auf dem Polter: Hinweis „E – Aus dem Polter nehmen“"
	)
	await _node.get_tree().process_frame
	await _node.get_tree().process_frame
	var pick_text: String = hud.interaction_text()
	_check.call(
		pick_text.contains(tr("INTERACT_PILE_TAKE")),
		"Hinweis neben dem Fadenkreuz („%s“)" % pick_text
	)
	_check.call(world.interact.press(), "E nimmt einen Stamm aus dem Polter")
	_check.call(me.logs.size() == 1, "Stamm auf der Trage (%d)" % me.logs.size())
	_check.call(world.interact.handover.incoming() == 1, "Stamm fliegt sichtbar zur Trage")
	await _node.get_tree().create_timer(SaleHandoverView.PICKUP_S + 0.15).timeout
	world.interact.release()
	_check.call(world.rig.carry_view.carrier_shown(), "Trage mit Stamm sichtbar")
	hud.refresh_carry()
	_check.call(hud.carry_text() != "", "Trage-Anzeige im HUD (%s)" % hud.carry_text())
	var back: PackedFloat64Array = world.player_world()
	var back_yaw: float = world.rig.yaw
	var t: Vector2 = world.logs.trader_at
	var front: Vector2 = (-t).normalized() if t.length() > 0.1 else Vector2(0.0, 1.0)
	var at: Vector2 = t + front * 3.0
	world.teleport(at.x, at.y, atan2(front.x, front.y))
	world.sync()
	await _node.get_tree().process_frame
	_check.call(me.logs.size() == 1, "kein Verkauf ohne Taste (User 2026-11-30)")
	_look_at(world, t.x, 1.0, t.y)
	world.interact.probe()
	await _node.get_tree().process_frame
	await _node.get_tree().process_frame
	var sell_text: String = hud.interaction_text()
	_check.call(
		world.interact.prompt.action == Interaction.Action.SELL and sell_text.contains("×"),
		"Hinweis „E – Stämme verkaufen“ am Händler („%s“)" % sell_text
	)
	_check.call(world.interact.press(), "E verkauft")
	_check.call(me.logs.is_empty(), "Stämme beim Händler abgegeben")
	_check.call(st.capital > capital_before, "Erlös beim Händler verbucht")
	var ho: SaleHandoverView = world.interact.handover
	await _node.get_tree().process_frame
	_check.call(ho.active() and ho.flying_count() >= 1, "Stamm fliegt von der Trage zur Waage")
	await (
		_node.get_tree().create_timer(ho.plan.duration() + 0.2 if ho.plan != null else 0.1).timeout
	)
	_check.call(world.logs.sales >= 1, "Waage hat gewogen")
	_check.call(not ho.active(), "Übergabe abgeschlossen (Geld ausgezahlt)")
	_check.call(not world.rig.carry_view.carrier_shown(), "Trage leer und ausgeblendet")
	# Auf den Stand zu laufen: Er ist eine Wand.
	await _walk_into(world, 60)
	var pw: PackedFloat64Array = world.player_world()
	var d: float = Vector2(pw[0], pw[1]).distance_to(t)
	_check.call(d >= 1.0, "Händlerstand blockiert (%.2f m vor der Mitte)" % d)
	# Seit Paket W sind die Gebäude begehbar: neben der Tür bleibt die Wand eine Wand.
	var adm: Array = ScreenshotInterior.building(world, "Admin")
	if _check.call(not adm.is_empty(), "Verwaltung begehbar") as bool:
		var m: InteriorLayout.Model = InteriorLayout.shared().model(str(adm[1]))
		var a_at: Vector2 = ScreenshotInterior.at_of(adm)
		var yaw: float = ScreenshotInterior.yaw_of(adm)
		var side: float = m.door.x + m.door_width * 0.5 + 2.5
		var start: Vector2 = InteriorLayout.to_world(Vector2(side, m.door.z - 4.0), a_at, yaw)
		var goal: Vector2 = InteriorLayout.to_world(Vector2(side, m.door.z + 3.0), a_at, yaw)
		world.teleport(start.x, start.y, 0.0)
		ScreenshotInterior.walk_to(world, goal, 150)
		var q: PackedFloat64Array = world.player_world()
		var lz: float = InteriorLayout.to_model(Vector2(q[0], q[1]), a_at, yaw).y
		_check.call(lz < m.door.z - 0.2, "Siedlungswand blockiert (%.2f m davor)" % (m.door.z - lz))
	world.teleport(back[0], back[1], back_yaw)
	_ok.call("Handholz: gefällt, getragen, verkauft (Kapital %.2f)" % st.capital)


## Begehbare Gebäude (Playtest-Runde 2, Paket W1): Der Bot geht durch die Tür in die Verwaltung
## (steht auf dem Boden innen) und in das Baubüro, dann die vier Treppenläufe des Wachturms hinauf
## auf die Plattform und läuft dort gegen das Geländer (fällt nicht hinunter).
func check_buildings(world: GameWorld) -> void:
	var back: PackedFloat64Array = world.player_world()
	var back_yaw: float = world.rig.yaw
	var n_models: int = InteriorLayout.shared().models.size()
	_check.call(n_models == 13, "Interior-Manifest und Gym-Halle geladen (%d Modelle)" % n_models)
	# Die Gebäude des Basislagers stehen erst auf gerodeter Fläche: für die Prüfung zeigen.
	world.fleet_view.buildings.update(1000.0, 0.0)
	_check.call(ScreenshotInterior.setup("inside", "Admin", world), "in die Verwaltung gegangen")
	var adm: Array = ScreenshotInterior.building(world, "Admin")
	if not adm.is_empty():
		var m: InteriorLayout.Model = InteriorLayout.shared().model(str(adm[1]))
		var pw: PackedFloat64Array = world.player_world()
		var lz: float = (
			InteriorLayout
			. to_model(
				Vector2(pw[0], pw[1]),
				ScreenshotInterior.at_of(adm),
				ScreenshotInterior.yaw_of(adm),
			)
			. y
		)
		_check.call(lz > m.door.z, "hinter der Türflucht (innen, %.2f m)" % (lz - m.door.z))
	_check.call(ScreenshotInterior.setup("inside", "SiteOffice", world), "ins Baubüro gegangen")
	_check.call(ScreenshotInterior.setup("tower", "top", world), "Wachturm hinaufgestiegen")
	var tower: Array = ScreenshotInterior.building(world, "Watchtower")
	if not tower.is_empty():
		var top: float = ScreenshotInterior.base_of(tower) + 9.26
		var rig: PlayerRig = world.rig
		_check.call(
			absf(rig.motion.pos.y - top) < 0.05, "auf der Plattform (%.2f m)" % rig.motion.pos.y
		)
		# Gegen das Geländer laufen: Die Füße bleiben auf der Plattform.
		var away: Vector2 = InteriorLayout.to_world(
			Vector2(0.0, 5.0), ScreenshotInterior.at_of(tower), ScreenshotInterior.yaw_of(tower)
		)
		ScreenshotInterior.walk_to(world, away, 120)
		for _i: int in 30:
			rig.move(PlayerMotion.Intent.new(), 1.0 / 60.0)
		_check.call(absf(rig.motion.pos.y - top) < 0.05, "Geländer hält")
	world.teleport(back[0], back[1], back_yaw)
	await _node.get_tree().process_frame
	_ok.call("Gebäude: Verwaltung und Baubüro betreten, Wachturm bestiegen")


## Blick der Kamera auf den Weltpunkt (x, Höhe über Grund, z).
func _look_at(world: GameWorld, wx: float, lift: float, wz: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var target: Vector3 = world.origin.to_local(wx, 0.0, wz)
	target.y = world.renderer.ground_y(target) + lift
	var d: Vector3 = target - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Läuft [param frames] Bilder geradeaus (1/60 s je Bild).
func _walk_into(world: GameWorld, frames: int) -> void:
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	for _i: int in frames:
		world.rig.move(it, 1.0 / 60.0)
	await _node.get_tree().process_frame


## Tag/Nacht und Wetter (M5.13 Punkt 4): nachts ist die Lichtquelle der Mond und die Szene bleibt
## hell genug, Regen und Gewitter erscheinen, das Lichter-Budget hält; danach wieder Mittag.
func check_sky(world: GameWorld) -> void:
	var view: SkyView = world.sky_view
	if (
		not _check.call(view != null and view.lights != null, "Himmel-Ansicht und Lichter gebaut")
		as bool
	):
		return
	var sess: GameSession = GameManager.session
	var sk: DefsSky.SkyDef = sess.defs.sky
	SkyCycle.set_phase(sk, sess.state.sky, SkyCycle.phase_at_solar(sk, 0.0))
	SkyCycle.force_weather(sk, sess.state.sky, SkyState.STORM)
	view.snap = true
	for _i: int in 3:
		await _node.get_tree().process_frame
	var sun: DirectionalLight3D = world.look.sun
	_check.call(world.look.sky_look().day < 0.05, "Nacht: Tag-Anteil unten")
	_check.call(sun.light_color.b > sun.light_color.r, "Nacht: Mondlicht bläulich")
	_check.call(world.look.env.ambient_light_energy > 0.35, "Nacht: Szene bleibt lesbar")
	_check.call(
		view.rain_particles.visible and view.rain_particles.amount_ratio > 0.5,
		"Gewitter: Regen fällt"
	)
	_check.call(
		view.lights.lit_lights <= view.lights.budget, "Lichter-Budget (%d)" % view.lights.lit_lights
	)
	_check.call(view.lights.glow_count <= NightLights.GLOW_MAX, "Leuchtpunkte begrenzt")
	SkyCycle.set_phase(sk, sess.state.sky, SkyCycle.phase_at_solar(sk, 0.5))
	SkyCycle.force_weather(sk, sess.state.sky, SkyState.CLEAR)
	for _i: int in 3:
		await _node.get_tree().process_frame
	_check.call(world.look.sky_look().day > 0.99, "Mittag: voller Tag")
	_check.call(not view.rain_particles.visible, "klar: kein Regen")
	_ok.call("Himmel: Nacht, Gewitter, Regen, Lichter-Budget, zurück zu Mittag")
